function siec = dd_siec_detekcji(liczbaKlas)
% Buduje siec detekcyjna w stylu YOLOX: bez anchorow, z rozdzielona glowica.
% Szkielet: SqueezeNet (wagi ImageNet, wbudowany w Deep Learning Toolbox).
% To NIE jest oryginalny YOLOX-Tiny - ten wymaga Computer Vision Toolbox.
% Wejscie:  H x W x 3 x B (H, W podzielne przez 16), po odjeciu sredniej ImageNet.
% Wyjscie:  H/8 x W/8 x (4 + 1 + liczbaKlas) x B:
%           [log-odleglosci l,t,r,b | obiektowosc | klasy]  (logity)
    siec = imagePretrainedNetwork('squeezenet');

    % Glowica klasyfikacyjna i ostatnie warstwy nie sa potrzebne
    nazwyWarstw = {siec.Layers.Name};
    indeksFire9 = find(strcmp(nazwyWarstw, 'fire9-concat'));
    siec = removeLayers(siec, nazwyWarstw(indeksFire9+1:end));

    % Bez warstwy wejsciowej siec przyjmuje dowolny rozmiar (w pelni splotowa)
    siec = removeLayers(siec, nazwyWarstw{1});

    % Dopelnienie 1 px, zeby siatka 8 px byla wyrownana z obrazem
    for nazwaWarstwy = {'conv1', 'pool1', 'pool3', 'pool5'}
        staraWarstwa = siec.Layers(strcmp({siec.Layers.Name}, nazwaWarstwy{1}));
        if strcmp(nazwaWarstwy{1}, 'conv1')
            nowaWarstwa = convolution2dLayer(staraWarstwa.FilterSize, staraWarstwa.NumFilters, ...
                'Stride', staraWarstwa.Stride, 'Padding', 1, 'Weights', staraWarstwa.Weights, ...
                'Bias', staraWarstwa.Bias, 'Name', staraWarstwa.Name);
        else
            nowaWarstwa = maxPooling2dLayer(staraWarstwa.PoolSize, 'Stride', staraWarstwa.Stride, ...
                'Padding', 1, 'Name', staraWarstwa.Name);
        end
        siec = replaceLayer(siec, nazwaWarstwy{1}, nowaWarstwa);
    end

    % Szyja: cechy z kroku 16 (fire9) powiekszone x2 + cechy z kroku 8 (fire5)
    siec = addLayers(siec, [
        convolution2dLayer(1, 128, 'Name', 'szyja_p16')
        resize2dLayer('Scale', 2, 'Method', 'nearest', 'Name', 'szyja_up')]);
    siec = addLayers(siec, convolution2dLayer(1, 128, 'Name', 'szyja_p8'));
    siec = addLayers(siec, [
        concatenationLayer(3, 2, 'Name', 'szyja_cat')
        blok('szyja', 96)]);
    siec = connectLayers(siec, 'fire9-concat', 'szyja_p16');
    siec = connectLayers(siec, 'fire5-concat', 'szyja_p8');
    siec = connectLayers(siec, 'szyja_up', 'szyja_cat/in1');
    siec = connectLayers(siec, 'szyja_p8', 'szyja_cat/in2');

    % Glowica rozdzielona (jak w YOLOX): osobno polozenie+obiektowosc i klasy.
    % Poczatkowy bias obiektowosci: na starcie siec zaklada 1% komorek z wada.
    biasObiektowosci = -log((1 - 0.01) / 0.01);
    siec = addLayers(siec, [
        blok('reg1', 96); blok('reg2', 96)
        convolution2dLayer(1, 5, 'Name', 'reg_wy', 'Bias', reshape(single([1 1 1 1 biasObiektowosci]), 1, 1, 5))]);
    siec = addLayers(siec, [
        blok('cls1', 96); blok('cls2', 96)
        convolution2dLayer(1, liczbaKlas, 'Name', 'cls_wy')]);
    siec = addLayers(siec, concatenationLayer(3, 2, 'Name', 'wyjscie'));
    siec = connectLayers(siec, 'szyja_relu', 'reg1');
    siec = connectLayers(siec, 'szyja_relu', 'cls1');
    siec = connectLayers(siec, 'reg_wy', 'wyjscie/in1');
    siec = connectLayers(siec, 'cls_wy', 'wyjscie/in2');

    siec = initialize(siec, dlarray(zeros(64, 64, 3, 1, 'single'), 'SSCB'));
end

function warstwy = blok(nazwa, liczbaFiltrow)
% splot 3x3 + normalizacja grupowa + ReLU
    warstwy = [convolution2dLayer(3, liczbaFiltrow, 'Padding', 1, 'Name', nazwa)
         groupNormalizationLayer(8, 'Name', [nazwa '_gn'])
         reluLayer('Name', [nazwa '_relu'])];
end
