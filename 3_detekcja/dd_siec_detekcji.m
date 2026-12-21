function net = dd_siec_detekcji(liczbaKlas)
% Buduje siec detekcyjna w stylu YOLOX: bez anchorow, z rozdzielona glowica.
% Szkielet: SqueezeNet (wagi ImageNet, wbudowany w Deep Learning Toolbox).
% To NIE jest oryginalny YOLOX-Tiny - ten wymaga Computer Vision Toolbox.
% Wejscie:  H x W x 3 x B (H, W podzielne przez 16), po odjeciu sredniej ImageNet.
% Wyjscie:  H/8 x W/8 x (4 + 1 + liczbaKlas) x B:
%           [log-odleglosci l,t,r,b | obiektowosc | klasy]  (logity)
    net = imagePretrainedNetwork('squeezenet');

    % Glowica klasyfikacyjna i ostatnie warstwy nie sa potrzebne
    nazwy = {net.Layers.Name};
    k = find(strcmp(nazwy, 'fire9-concat'));
    net = removeLayers(net, nazwy(k+1:end));

    % Bez warstwy wejsciowej siec przyjmuje dowolny rozmiar (w pelni splotowa)
    net = removeLayers(net, nazwy{1});

    % Dopelnienie 1 px, zeby siatka 8 px byla wyrownana z obrazem
    for w = {'conv1', 'pool1', 'pool3', 'pool5'}
        L = net.Layers(strcmp({net.Layers.Name}, w{1}));
        if strcmp(w{1}, 'conv1')
            N = convolution2dLayer(L.FilterSize, L.NumFilters, 'Stride', L.Stride, ...
                'Padding', 1, 'Weights', L.Weights, 'Bias', L.Bias, 'Name', L.Name);
        else
            N = maxPooling2dLayer(L.PoolSize, 'Stride', L.Stride, 'Padding', 1, 'Name', L.Name);
        end
        net = replaceLayer(net, w{1}, N);
    end

    % Szyja: cechy z kroku 16 (fire9) powiekszone x2 + cechy z kroku 8 (fire5)
    net = addLayers(net, [
        convolution2dLayer(1, 128, 'Name', 'szyja_p16')
        resize2dLayer('Scale', 2, 'Method', 'nearest', 'Name', 'szyja_up')]);
    net = addLayers(net, convolution2dLayer(1, 128, 'Name', 'szyja_p8'));
    net = addLayers(net, [
        concatenationLayer(3, 2, 'Name', 'szyja_cat')
        blok('szyja', 96)]);
    net = connectLayers(net, 'fire9-concat', 'szyja_p16');
    net = connectLayers(net, 'fire5-concat', 'szyja_p8');
    net = connectLayers(net, 'szyja_up', 'szyja_cat/in1');
    net = connectLayers(net, 'szyja_p8', 'szyja_cat/in2');

    % Glowica rozdzielona (jak w YOLOX): osobno polozenie+obiektowosc i klasy
    b0 = -log((1 - 0.01) / 0.01);
    net = addLayers(net, [
        blok('reg1', 96); blok('reg2', 96)
        convolution2dLayer(1, 5, 'Name', 'reg_wy', 'Bias', reshape(single([1 1 1 1 b0]), 1, 1, 5))]);
    net = addLayers(net, [
        blok('cls1', 96); blok('cls2', 96)
        convolution2dLayer(1, liczbaKlas, 'Name', 'cls_wy')]);
    net = addLayers(net, concatenationLayer(3, 2, 'Name', 'wyjscie'));
    net = connectLayers(net, 'szyja_relu', 'reg1');
    net = connectLayers(net, 'szyja_relu', 'cls1');
    net = connectLayers(net, 'reg_wy', 'wyjscie/in1');
    net = connectLayers(net, 'cls_wy', 'wyjscie/in2');

    net = initialize(net, dlarray(zeros(64, 64, 3, 1, 'single'), 'SSCB'));
end

function L = blok(nazwa, n)
    L = [convolution2dLayer(3, n, 'Padding', 1, 'Name', nazwa)
         groupNormalizationLayer(8, 'Name', [nazwa '_gn'])
         reluLayer('Name', [nazwa '_relu'])];
end
