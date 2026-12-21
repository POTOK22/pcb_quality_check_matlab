function model = dd_trenuj_detektor(folder, epoki, plikModelu)
% Uczy detektor wad na zbiorze COCO i zapisuje dd_model_detekcji.mat.
% Uzycie: dd_trenuj_detektor('images')   (dziala na CPU; GPU, gdy jest dostepne)
    if nargin < 1, folder = 'images'; end
    if nargin < 2, epoki = 40; end
    if nargin < 3, plikModelu = 'dd_model_detekcji.mat'; end
    SKALA = 0.5;  N = 384;  PARTIA = 8;  WYCINKI = 2;   % wycinki na obraz i epoke
    LR_GLOWICA = 1e-3;  LR_SZKIELET = 2e-4;

    rng(1);
    [zbior, klasy] = dd_wczytaj_coco(folder);
    zb = zbior([zbior.czesc] == "trening");
    fprintf('Trening: %d obrazow, %d epok\n', numel(zb), epoki);
    obrazy = cell(numel(zb), 1);
    for i = 1:numel(zb)
        obrazy{i} = imresize(im2uint8(imread(fullfile(folder, zb(i).plik))), SKALA);
    end

    model.net = dd_siec_detekcji(numel(klasy));
    model.klasy = klasy;
    model.skala = SKALA;
    model.srednia = reshape(single([123.675 116.28 103.53]), 1, 1, 3);
    model.prog = 0.3;
    gpu = canUseGPU;

    L = model.net.Learnables;
    nowe = startsWith(L.Layer, ["szyja", "reg", "cls"]);
    g1 = []; s1 = []; g2 = []; s2 = [];
    naEpoke = floor(numel(zb) * WYCINKI / PARTIA);
    krokow = epoki * naEpoke;  krok = 0;  t0 = tic;
    for e = 1:epoki
        kolej = repmat(randperm(numel(zb)), 1, WYCINKI);
        suma = 0;
        for b = 1:naEpoke
            krok = krok + 1;
            X = zeros(N, N, 3, PARTIA, 'single');
            T = zeros(N/8, N/8, 5 + numel(klasy), PARTIA, 'single');
            for j = 1:PARTIA
                i = kolej((b-1)*PARTIA + j);
                [x, box, kl] = wycinek(obrazy{i}, zb(i).bbox * SKALA, zb(i).klasa, N);
                X(:,:,:,j) = x - model.srednia;
                T(:,:,:,j) = cele(box, kl, N/8, numel(klasy));
            end
            X = dlarray(X, 'SSCB');
            if gpu, X = gpuArray(X); T = gpuArray(T); end
            [strata, G] = dlfeval(@krokStraty, model.net, X, T);

            % Przycinanie gradientu i osobne tempo uczenia dla szkieletu
            norma = sqrt(sum(cellfun(@(v) double(gather(extractdata(sum(v(:).^2)))), G.Value)));
            G.Value = cellfun(@(v) v * min(1, 10 / (norma + eps)), G.Value, 'UniformOutput', false);
            wsp = min(1, krok / 100) * (0.02 + 0.98 * 0.5 * (1 + cos(pi * krok / krokow)));
            L = model.net.Learnables;
            [Lg, g1, s1] = adamupdate(L(nowe,:), G(nowe,:), g1, s1, krok, LR_GLOWICA * wsp);
            [Ls, g2, s2] = adamupdate(L(~nowe,:), G(~nowe,:), g2, s2, krok, LR_SZKIELET * wsp);
            L(nowe,:) = Lg;  L(~nowe,:) = Ls;
            model.net.Learnables = L;
            suma = suma + double(gather(extractdata(strata)));
        end
        fprintf('epoka %d/%d  strata %.3f  czas %.1f min\n', e, epoki, suma/naEpoke, toc(t0)/60);
        if mod(e, 10) == 0 && e < epoki
            dd_ocena_detekcji(folder, model, "walidacja");
            save(strrep(plikModelu, '.mat', '_posredni.mat'), 'model');
        end
    end

    % Prog pewnosci: najlepsze F1 na walidacji (test zostaje nietkniety)
    [~, det] = dd_ocena_detekcji(folder, model, "walidacja");
    nGT = sum(arrayfun(@(z) numel(z.klasa), zbior([zbior.czesc] == "walidacja")));
    progi = 0.05:0.01:0.9;
    F1 = arrayfun(@(p) 2*sum(det.TP & det.pewnosc >= p) / (sum(det.pewnosc >= p) + nGT), progi);
    [~, m] = max(F1);
    model.prog = progi(m);
    save(plikModelu, 'model');
    fprintf('Zapisano %s (prog %.2f, F1 walidacja %.3f)\n', plikModelu, model.prog, F1(m));
end

function [x, box, kl] = wycinek(I, box, kl, N)
% Losowy wycinek wokol wady + zmiana skali, odbicia, transpozycja, jasnosc/kolor.
    n = round(N * (0.85 + 0.3*rand));
    [H, W, ~] = size(I);
    if rand < 0.85
        b = box(randi(size(box,1)), :);
        sr = b(1:2) + b(3:4)/2 + (rand(1,2) - 0.5) * n * 0.8;
    else
        sr = rand(1,2) .* [W H];
    end
    x0 = round(min(max(sr - n/2, 0), max([W H] - n, 0)));
    x = I(x0(2)+1:min(H, x0(2)+n), x0(1)+1:min(W, x0(1)+n), :);
    x = padarray(x, [n - size(x,1), n - size(x,2)], 'replicate', 'post');
    x = single(imresize(x, [N N]));

    p = [box(:,1:2) - x0, box(:,1:2) + box(:,3:4) - x0] * N / n;
    c = min(max(p, 0), N);
    pole = @(q) (q(:,3)-q(:,1)) .* (q(:,4)-q(:,2));
    ok = pole(c) > 0.4 * pole(p);
    c = c(ok,:);  kl = kl(ok);
    if rand < 0.5, x = fliplr(x); c = [N - c(:,3), c(:,2), N - c(:,1), c(:,4)]; end
    if rand < 0.5, x = flipud(x); c = [c(:,1), N - c(:,4), c(:,3), N - c(:,2)]; end
    if rand < 0.5, x = permute(x, [2 1 3]); c = c(:, [2 1 4 3]); end
    x = x .* reshape(0.85 + 0.3*rand(1,3), 1, 1, 3) * (0.85 + 0.3*rand) + 20*(rand - 0.5);
    x = min(max(x, 0), 255);
    box = c;
end

function T = cele(box, kl, n, K)
% Przypisanie jak w YOLOX (center sampling): dodatnie sa komorki blisko srodka wady.
% Kanaly: 1-4 odleglosci l,t,r,b w krokach siatki; 5 obiektowosc; 6.. klasa.
    T = zeros(n, n, 5 + K, 'single');
    [gx, gy] = meshgrid((1:n) - 0.5);
    box = box / 8;
    [~, por] = sort((box(:,3)-box(:,1)) .* (box(:,4)-box(:,2)), 'descend');
    for i = por.'                    % mniejsze wady nadpisuja wieksze
        b = box(i,:);  s = [b(1)+b(3), b(2)+b(4)] / 2;
        odl = cat(3, gx - b(1), gy - b(2), b(3) - gx, b(4) - gy);
        d = max(abs(gx - s(1)), abs(gy - s(2)));
        m = d <= 1.5 & min(odl, [], 3) > 0.05;
        if ~any(m(:)), continue; end
        v = cat(3, odl, ones(n), repmat(reshape(double(1:K == kl(i)), 1, 1, K), n, n));
        T = T .* ~m + single(v) .* m;
    end
end

function [strata, G] = krokStraty(net, X, T)
    Y = stripdims(forward(net, X));
    poz = T(:,:,5,:);
    n = max(sum(poz, 'all'), 1);

    % Polozenie: 1 - GIoU na komorkach dodatnich
    P = exp(min(Y(:,:,1:4,:), 6));  Q = T(:,:,1:4,:);
    mn = min(P, Q);  mx = max(P, Q);
    cz = (mn(:,:,1,:) + mn(:,:,3,:)) .* (mn(:,:,2,:) + mn(:,:,4,:));
    su = (P(:,:,1,:) + P(:,:,3,:)) .* (P(:,:,2,:) + P(:,:,4,:)) + ...
         (Q(:,:,1,:) + Q(:,:,3,:)) .* (Q(:,:,2,:) + Q(:,:,4,:)) - cz;
    ob = (mx(:,:,1,:) + mx(:,:,3,:)) .* (mx(:,:,2,:) + mx(:,:,4,:));
    iou = cz ./ (su + 1e-6);
    sBox = sum((1 - iou + (ob - su) ./ (ob + 1e-6)) .* poz, 'all') / n;

    % Obiektowosc: focal loss (wad jest bardzo malo wzgledem tla)
    o = Y(:,:,5,:);  p = sigmoid(o);
    bce = max(o, 0) - o .* poz + log(1 + exp(-abs(o)));
    waga = poz .* 0.5 .* (1 - p).^2 + (1 - poz) .* 0.5 .* p.^2;
    sObj = sum(waga .* bce, 'all') / n;

    % Klasa: cel = IoU (jak w YOLOX), tylko komorki dodatnie
    c = Y(:,:,6:end,:);  cel = T(:,:,6:end,:) .* extractdata(iou);
    bce = max(c, 0) - c .* cel + log(1 + exp(-abs(c)));
    sCls = sum(bce .* poz, 'all') / n;

    strata = 2 * sBox + 4 * sObj + sCls;
    G = dlgradient(strata, net.Learnables);
end
