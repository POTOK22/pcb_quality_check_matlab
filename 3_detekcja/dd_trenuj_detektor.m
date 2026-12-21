function model = dd_trenuj_detektor(folderObrazow, liczbaEpok, plikModelu)
% Uczy detektor wad na zbiorze COCO i zapisuje dd_model_detekcji.mat.
% Uzycie: dd_trenuj_detektor('images')   (dziala na CPU; GPU, gdy jest dostepne)
    if nargin < 1, folderObrazow = 'images'; end
    if nargin < 2, liczbaEpok = 40; end
    if nargin < 3, plikModelu = 'dd_model_detekcji.mat'; end
    SKALA = 0.5;                  % zmniejszenie zdjec przed treningiem
    ROZMIAR_WYCINKA = 384;        % bok kwadratowego wycinka podawanego sieci [px]
    ROZMIAR_PARTII = 8;           % wycinki w jednym kroku uczenia
    WYCINKI_NA_OBRAZ = 2;         % wycinki z kazdego obrazu w jednej epoce
    TEMPO_UCZENIA_GLOWICY = 1e-3;     % nowe warstwy (szyja i glowica)
    TEMPO_UCZENIA_SZKIELETU = 2e-4;   % wstepnie wytrenowany SqueezeNet

    rng(1);
    [zbior, klasy] = dd_wczytaj_coco(folderObrazow);
    zbiorTreningowy = zbior([zbior.czesc] == "trening");
    liczbaObrazow = numel(zbiorTreningowy);
    fprintf('Trening: %d obrazow, %d epok\n', liczbaObrazow, liczbaEpok);
    obrazy = cell(liczbaObrazow, 1);
    for nrObrazu = 1:liczbaObrazow
        obrazy{nrObrazu} = imresize(im2uint8(imread(fullfile(folderObrazow, zbiorTreningowy(nrObrazu).plik))), SKALA);
    end

    model.net = dd_siec_detekcji(numel(klasy));
    model.klasy = klasy;
    model.skala = SKALA;
    model.srednia = reshape(single([123.675 116.28 103.53]), 1, 1, 3);
    model.prog = 0.3;
    czyGpu = canUseGPU;

    parametry = model.net.Learnables;
    czyGlowica = startsWith(parametry.Layer, ["szyja", "reg", "cls"]);
    % stan optymalizatora Adam: srednie gradientu i kwadratu gradientu
    sredniGradGlowicy = []; sredniKwGradGlowicy = [];
    sredniGradSzkieletu = []; sredniKwGradSzkieletu = [];
    krokowNaEpoke = floor(liczbaObrazow * WYCINKI_NA_OBRAZ / ROZMIAR_PARTII);
    liczbaKrokow = liczbaEpok * krokowNaEpoke;  krok = 0;  stoper = tic;
    for epoka = 1:liczbaEpok
        kolejnoscObrazow = repmat(randperm(liczbaObrazow), 1, WYCINKI_NA_OBRAZ);
        sumaStraty = 0;
        for nrPartii = 1:krokowNaEpoke
            krok = krok + 1;
            wejscie = zeros(ROZMIAR_WYCINKA, ROZMIAR_WYCINKA, 3, ROZMIAR_PARTII, 'single');
            celePartii = zeros(ROZMIAR_WYCINKA/8, ROZMIAR_WYCINKA/8, 5 + numel(klasy), ROZMIAR_PARTII, 'single');
            for nrWPartii = 1:ROZMIAR_PARTII
                nrObrazu = kolejnoscObrazow((nrPartii-1)*ROZMIAR_PARTII + nrWPartii);
                [wycinekObrazu, prostokaty, klasyWad] = wytnij(obrazy{nrObrazu}, ...
                    zbiorTreningowy(nrObrazu).bbox * SKALA, zbiorTreningowy(nrObrazu).klasa, ROZMIAR_WYCINKA);
                wejscie(:,:,:,nrWPartii) = wycinekObrazu - model.srednia;
                celePartii(:,:,:,nrWPartii) = celeUczenia(prostokaty, klasyWad, ROZMIAR_WYCINKA/8, numel(klasy));
            end
            wejscie = dlarray(wejscie, 'SSCB');
            if czyGpu, wejscie = gpuArray(wejscie); celePartii = gpuArray(celePartii); end
            [strata, gradienty] = dlfeval(@krokStraty, model.net, wejscie, celePartii);

            % Przycinanie gradientu i osobne tempo uczenia dla szkieletu
            normaGradientu = sqrt(sum(cellfun(@(v) double(gather(extractdata(sum(v(:).^2)))), gradienty.Value)));
            gradienty.Value = cellfun(@(v) v * min(1, 10 / (normaGradientu + eps)), gradienty.Value, 'UniformOutput', false);
            % rozgrzewka przez 100 krokow, potem spadek kosinusowy
            mnoznikTempa = min(1, krok / 100) * (0.02 + 0.98 * 0.5 * (1 + cos(pi * krok / liczbaKrokow)));
            parametry = model.net.Learnables;
            [noweParametryGlowicy, sredniGradGlowicy, sredniKwGradGlowicy] = adamupdate( ...
                parametry(czyGlowica,:), gradienty(czyGlowica,:), sredniGradGlowicy, sredniKwGradGlowicy, ...
                krok, TEMPO_UCZENIA_GLOWICY * mnoznikTempa);
            [noweParametrySzkieletu, sredniGradSzkieletu, sredniKwGradSzkieletu] = adamupdate( ...
                parametry(~czyGlowica,:), gradienty(~czyGlowica,:), sredniGradSzkieletu, sredniKwGradSzkieletu, ...
                krok, TEMPO_UCZENIA_SZKIELETU * mnoznikTempa);
            parametry(czyGlowica,:) = noweParametryGlowicy;
            parametry(~czyGlowica,:) = noweParametrySzkieletu;
            model.net.Learnables = parametry;
            sumaStraty = sumaStraty + double(gather(extractdata(strata)));
        end
        fprintf('epoka %d/%d  strata %.3f  czas %.1f min\n', epoka, liczbaEpok, sumaStraty/krokowNaEpoke, toc(stoper)/60);
        if mod(epoka, 10) == 0 && epoka < liczbaEpok
            dd_ocena_detekcji(folderObrazow, model, "walidacja");
            save(strrep(plikModelu, '.mat', '_posredni.mat'), 'model');
        end
    end

    % Prog pewnosci: najlepsze F1 na walidacji (test zostaje nietkniety)
    [~, detekcje] = dd_ocena_detekcji(folderObrazow, model, "walidacja");
    liczbaWadWalidacji = sum(arrayfun(@(element) numel(element.klasa), zbior([zbior.czesc] == "walidacja")));
    progi = 0.05:0.01:0.9;
    F1 = arrayfun(@(prog) 2*sum(detekcje.TP & detekcje.pewnosc >= prog) / ...
        (sum(detekcje.pewnosc >= prog) + liczbaWadWalidacji), progi);
    [~, indeksNajlepszego] = max(F1);
    model.prog = progi(indeksNajlepszego);
    save(plikModelu, 'model');
    fprintf('Zapisano %s (prog %.2f, F1 walidacja %.3f)\n', plikModelu, model.prog, F1(indeksNajlepszego));
end

function [wycinekObrazu, prostokaty, klasyWad] = wytnij(obraz, prostokaty, klasyWad, rozmiarWycinka)
% Losowy wycinek wokol wady + zmiana skali, odbicia, transpozycja, jasnosc/kolor.
% prostokaty: wejscie [x y w h], wyjscie [x1 y1 x2 y2] w pikselach wycinka.
    bokWycinka = round(rozmiarWycinka * (0.85 + 0.3*rand));
    [wysokosc, szerokosc, ~] = size(obraz);
    if rand < 0.85
        wada = prostokaty(randi(size(prostokaty,1)), :);
        srodek = wada(1:2) + wada(3:4)/2 + (rand(1,2) - 0.5) * bokWycinka * 0.8;
    else
        srodek = rand(1,2) .* [szerokosc wysokosc];
    end
    lewyGorny = round(min(max(srodek - bokWycinka/2, 0), max([szerokosc wysokosc] - bokWycinka, 0)));
    wycinekObrazu = obraz(lewyGorny(2)+1:min(wysokosc, lewyGorny(2)+bokWycinka), ...
        lewyGorny(1)+1:min(szerokosc, lewyGorny(1)+bokWycinka), :);
    wycinekObrazu = padarray(wycinekObrazu, [bokWycinka - size(wycinekObrazu,1), ...
        bokWycinka - size(wycinekObrazu,2)], 'replicate', 'post');
    wycinekObrazu = single(imresize(wycinekObrazu, [rozmiarWycinka rozmiarWycinka]));

    naroznikiPelne = [prostokaty(:,1:2) - lewyGorny, prostokaty(:,1:2) + prostokaty(:,3:4) - lewyGorny] * rozmiarWycinka / bokWycinka;
    naroznikiPrzyciete = min(max(naroznikiPelne, 0), rozmiarWycinka);
    pole = @(narozniki) (narozniki(:,3)-narozniki(:,1)) .* (narozniki(:,4)-narozniki(:,2));
    czyWidoczna = pole(naroznikiPrzyciete) > 0.4 * pole(naroznikiPelne);
    narozniki = naroznikiPrzyciete(czyWidoczna,:);  klasyWad = klasyWad(czyWidoczna);
    if rand < 0.5
        wycinekObrazu = fliplr(wycinekObrazu);
        narozniki = [rozmiarWycinka - narozniki(:,3), narozniki(:,2), rozmiarWycinka - narozniki(:,1), narozniki(:,4)];
    end
    if rand < 0.5
        wycinekObrazu = flipud(wycinekObrazu);
        narozniki = [narozniki(:,1), rozmiarWycinka - narozniki(:,4), narozniki(:,3), rozmiarWycinka - narozniki(:,2)];
    end
    if rand < 0.5
        wycinekObrazu = permute(wycinekObrazu, [2 1 3]);
        narozniki = narozniki(:, [2 1 4 3]);
    end
    wycinekObrazu = wycinekObrazu .* reshape(0.85 + 0.3*rand(1,3), 1, 1, 3) * (0.85 + 0.3*rand) + 20*(rand - 0.5);
    wycinekObrazu = min(max(wycinekObrazu, 0), 255);
    prostokaty = narozniki;
end

function cele = celeUczenia(narozniki, klasyWad, rozmiarSiatki, liczbaKlas)
% Przypisanie jak w YOLOX (center sampling): dodatnie sa komorki blisko srodka wady.
% Kanaly: 1-4 odleglosci l,t,r,b w krokach siatki; 5 obiektowosc; 6.. klasa.
    cele = zeros(rozmiarSiatki, rozmiarSiatki, 5 + liczbaKlas, 'single');
    [srodekX, srodekY] = meshgrid((1:rozmiarSiatki) - 0.5);
    narozniki = narozniki / 8;
    [~, kolejnosc] = sort((narozniki(:,3)-narozniki(:,1)) .* (narozniki(:,4)-narozniki(:,2)), 'descend');
    for nrWady = kolejnosc.'               % mniejsze wady nadpisuja wieksze
        wada = narozniki(nrWady,:);
        srodekWady = [wada(1)+wada(3), wada(2)+wada(4)] / 2;
        odleglosci = cat(3, srodekX - wada(1), srodekY - wada(2), wada(3) - srodekX, wada(4) - srodekY);
        odlegloscOdSrodka = max(abs(srodekX - srodekWady(1)), abs(srodekY - srodekWady(2)));
        czyDodatnia = odlegloscOdSrodka <= 1.5 & min(odleglosci, [], 3) > 0.05;
        if ~any(czyDodatnia(:)), continue; end
        wartosci = cat(3, odleglosci, ones(rozmiarSiatki), ...
            repmat(reshape(double(1:liczbaKlas == klasyWad(nrWady)), 1, 1, liczbaKlas), rozmiarSiatki, rozmiarSiatki));
        cele = cele .* ~czyDodatnia + single(wartosci) .* czyDodatnia;
    end
end

function [strata, gradienty] = krokStraty(siec, wejscie, cele)
    wyjscie = stripdims(forward(siec, wejscie));
    czyDodatnia = cele(:,:,5,:);
    liczbaDodatnich = max(sum(czyDodatnia, 'all'), 1);

    % Polozenie: 1 - GIoU na komorkach dodatnich
    % (odleglosci od srodka komorki do krawedzi: 1 lewo, 2 gora, 3 prawo, 4 dol)
    przewidziane = exp(min(wyjscie(:,:,1:4,:), 6));  wzorzec = cele(:,:,1:4,:);
    mniejsze = min(przewidziane, wzorzec);  wieksze = max(przewidziane, wzorzec);
    poleWspolne = (mniejsze(:,:,1,:) + mniejsze(:,:,3,:)) .* (mniejsze(:,:,2,:) + mniejsze(:,:,4,:));
    poleSumy = (przewidziane(:,:,1,:) + przewidziane(:,:,3,:)) .* (przewidziane(:,:,2,:) + przewidziane(:,:,4,:)) + ...
         (wzorzec(:,:,1,:) + wzorzec(:,:,3,:)) .* (wzorzec(:,:,2,:) + wzorzec(:,:,4,:)) - poleWspolne;
    poleObejmujace = (wieksze(:,:,1,:) + wieksze(:,:,3,:)) .* (wieksze(:,:,2,:) + wieksze(:,:,4,:));
    iou = poleWspolne ./ (poleSumy + 1e-6);
    strataPolozenia = sum((1 - iou + (poleObejmujace - poleSumy) ./ (poleObejmujace + 1e-6)) .* czyDodatnia, 'all') ...
        / liczbaDodatnich;

    % Obiektowosc: focal loss (wad jest bardzo malo wzgledem tla)
    logitObiektowosci = wyjscie(:,:,5,:);  pObiektowosci = sigmoid(logitObiektowosci);
    entropiaKrzyzowa = max(logitObiektowosci, 0) - logitObiektowosci .* czyDodatnia + ...
        log(1 + exp(-abs(logitObiektowosci)));
    waga = czyDodatnia .* 0.5 .* (1 - pObiektowosci).^2 + (1 - czyDodatnia) .* 0.5 .* pObiektowosci.^2;
    strataObiektowosci = sum(waga .* entropiaKrzyzowa, 'all') / liczbaDodatnich;

    % Klasa: cel = IoU (jak w YOLOX), tylko komorki dodatnie
    logityKlas = wyjscie(:,:,6:end,:);  celKlas = cele(:,:,6:end,:) .* extractdata(iou);
    entropiaKrzyzowa = max(logityKlas, 0) - logityKlas .* celKlas + log(1 + exp(-abs(logityKlas)));
    strataKlas = sum(entropiaKrzyzowa .* czyDodatnia, 'all') / liczbaDodatnich;

    strata = 2 * strataPolozenia + 4 * strataObiektowosci + strataKlas;
    gradienty = dlgradient(strata, siec.Learnables);
end
