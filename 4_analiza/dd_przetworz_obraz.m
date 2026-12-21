function rekordy = dd_przetworz_obraz(plik, nrObrazu, prostokatyWad, maSSIM, cfg, katalogTymczasowy, katalogPrzykladow)
% Jakosc jednego obrazu po kompresji (bez kanalu): oryginal PNG, JPEG(Q),
% PNG ponowny, TIFF bez kompresji, TIFF LZW.
% rekordy: wektor rekordow (struktura), po jednym na wariant - patrz rekord() nizej.
    rekordy = repmat(rekord(), 0, 1);
    sciezkaObrazu = fullfile(plik.folder, plik.name);

    try
        obraz = imread(sciezkaObrazu);
    catch ME
        warning('Nie mozna odczytac %s: %s', sciezkaObrazu, ME.message);
        return;
    end
    if ~(isa(obraz, 'uint8') || isa(obraz, 'uint16'))
        warning('Pominieto %s (oczekiwano uint8 lub uint16).', sciezkaObrazu);
        return;
    end
    if ~(ismatrix(obraz) || (ndims(obraz) == 3 && size(obraz,3) == 3))
        warning('Pominieto %s (obraz musi byc szary lub RGB).', sciezkaObrazu);
        return;
    end

    bajtyNaKanal = 1 + isa(obraz, 'uint16');
    info = struct('nazwa', string(plik.name), 'wysokosc', size(obraz,1), 'szerokosc', size(obraz,2), ...
        'liczbaKanalow', size(obraz,3), 'bityNaKanal', 8*bajtyNaKanal, ...
        'rozmiarRawB', double(numel(obraz)) * bajtyNaKanal, ...
        'rozmiarOryginaluB', double(plik.bytes), 'fps', cfg.FPS, 'liczbaWad', 0);
    [maskaWad, info.liczbaWad] = utworzMaskeWad(prostokatyWad, plik.name, info.wysokosc, info.szerokosc);

    % referencja: oryginal PNG
    rekordy(end+1,1) = rekord(info, 'PNG_original', NaN, info.rozmiarOryginaluB, ...
        metrykiJakosci(obraz, obraz, maskaWad, maSSIM));

    zapiszPrzyklady = cfg.ZAPISZ_PRZYKLADY && nrObrazu <= cfg.LICZBA_PRZYKLADOW;
    if zapiszPrzyklady
        copyfile(sciezkaObrazu, fullfile(katalogPrzykladow, sprintf('PCB_%02d_oryginal.png', nrObrazu)));
    end

    % kompresja stratna JPEG
    for jakosc = cfg.JAKOSCI_JPEG
        try
            [obrazOdebrany, rozmiarPlikuB, sciezkaPliku] = dd_kompresja(obraz, 'JPEG', jakosc, katalogTymczasowy);
            rekordy(end+1,1) = rekord(info, 'JPEG', jakosc, rozmiarPlikuB, ...
                metrykiJakosci(obraz, obrazOdebrany, maskaWad, maSSIM)); %#ok<AGROW>
            if zapiszPrzyklady && any(jakosc == cfg.JAKOSCI_PRZYKLADOW)
                copyfile(sciezkaPliku, fullfile(katalogPrzykladow, sprintf('PCB_%02d_JPEG_Q%03d.jpg', nrObrazu, jakosc)));
            end
        catch ME
            warning('JPEG %s, Q=%d: %s', plik.name, jakosc, ME.message);
        end
    end

    % formaty bezstratne
    for formatPliku = ["PNG_ponowny", "TIFF_brak_kompresji", "TIFF_LZW"]
        try
            [obrazOdebrany, rozmiarPlikuB] = dd_kompresja(obraz, char(formatPliku), NaN, katalogTymczasowy);
            rekordy(end+1,1) = rekord(info, char(formatPliku), NaN, rozmiarPlikuB, ...
                metrykiJakosci(obraz, obrazOdebrany, maskaWad, maSSIM)); %#ok<AGROW>
        catch ME
            warning('%s / %s: %s', formatPliku, plik.name, ME.message);
        end
    end
end

function miary = metrykiJakosci(oryginal, odebrany, maskaWad, maSSIM)
% Jakosc obrazu odebranego wzgledem oryginalu:
% miary = [MSE, PSNR, SSIM, MSE_ROI, PSNR_ROI]. ROI = prostokaty wad z COCO (maska).
    if ~isequal(size(oryginal), size(odebrany))
        error('Wymiary obrazu i referencji sa rozne.');
    end
    maksWartoscPiksela = double(intmax(class(oryginal)));
    roznica = double(oryginal) - double(odebrany);
    mse = mean(roznica(:).^2);
    if mse == 0
        psnrObrazu = Inf;  ssimSrednie = 1;
    else
        psnrObrazu = 10 * log10(maksWartoscPiksela^2 / mse);
        ssimSrednie = NaN;
        if maSSIM
            try
                ssimKanalow = nan(size(oryginal,3), 1);
                for nrKanalu = 1:size(oryginal,3)
                    ssimKanalow(nrKanalu) = ssim(odebrany(:,:,nrKanalu), oryginal(:,:,nrKanalu));
                end
                ssimSrednie = mean(ssimKanalow);
            catch
            end
        end
    end

    mseRoi = NaN;  psnrRoi = NaN;
    if any(maskaWad(:))
        roznicaWRoi = roznica(repmat(maskaWad, [1 1 size(oryginal,3)]));
        mseRoi = mean(roznicaWRoi.^2);
        if mseRoi == 0, psnrRoi = Inf;
        else, psnrRoi = 10 * log10(maksWartoscPiksela^2 / mseRoi);
        end
    end
    miary = [mse, psnrObrazu, ssimSrednie, mseRoi, psnrRoi];
end

function [maskaWad, liczbaWad] = utworzMaskeWad(prostokatyWad, nazwaObrazu, wysokosc, szerokosc)
% Maska logiczna wysokosc x szerokosc prostokatow wad z COCO dla danego obrazu.
    maskaWad = false(wysokosc, szerokosc);
    liczbaWad = 0;
    klucz = lower(char(nazwaObrazu));
    if ~isKey(prostokatyWad, klucz), return; end
    prostokaty = prostokatyWad(klucz);
    liczbaWad = size(prostokaty, 1);
    for nrWady = 1:liczbaWad
        x1 = max(1, floor(prostokaty(nrWady,1)) + 1);
        x2 = min(szerokosc, ceil(prostokaty(nrWady,1) + prostokaty(nrWady,3)));
        y1 = max(1, floor(prostokaty(nrWady,2)) + 1);
        y2 = min(wysokosc, ceil(prostokaty(nrWady,2) + prostokaty(nrWady,4)));
        if x1 <= x2 && y1 <= y2
            maskaWad(y1:y2, x1:x2) = true;
        end
    end
end

function wiersz = rekord(info, wariant, jakosc, rozmiarPlikuB, miary)
% Jeden wiersz wyniku. Bez argumentow: pusty rekord (wzorzec pol).
% rozmiarPlikuB: rozmiar po kodowaniu [B], miary: wynik metrykiJakosci().
    wiersz = struct('Obraz', "", 'Wariant', "", 'JPEG_Q', NaN, ...
        'Szerokosc_px', NaN, 'Wysokosc_px', NaN, 'Kanaly', NaN, ...
        'Bity_na_kanal', NaN, 'PNG_zrodlowy_KiB', NaN, ...
        'Rozmiar_KiB', NaN, 'RAW_KiB', NaN, 'Wsp_RAW', NaN, ...
        'Wsp_PNG', NaN, 'Bity_na_piksel', NaN, 'MSE', NaN, ...
        'PSNR_dB', NaN, 'SSIM', NaN, 'Mbps_10', NaN, 'Mbps_30', NaN, ...
        'Mbps_60', NaN, 'Liczba_defektow_COCO', NaN, ...
        'MSE_ROI', NaN, 'PSNR_ROI_dB', NaN);
    if nargin == 0, return; end

    rozmiarPlikuB = double(rozmiarPlikuB);
    wiersz.Obraz = info.nazwa;
    wiersz.Wariant = string(wariant);
    wiersz.JPEG_Q = jakosc;
    wiersz.Szerokosc_px = info.szerokosc;
    wiersz.Wysokosc_px = info.wysokosc;
    wiersz.Kanaly = info.liczbaKanalow;
    wiersz.Bity_na_kanal = info.bityNaKanal;
    wiersz.PNG_zrodlowy_KiB = info.rozmiarOryginaluB / 1024;
    wiersz.Rozmiar_KiB = rozmiarPlikuB / 1024;
    wiersz.RAW_KiB = info.rozmiarRawB / 1024;
    wiersz.Wsp_RAW = info.rozmiarRawB / rozmiarPlikuB;
    wiersz.Wsp_PNG = info.rozmiarOryginaluB / rozmiarPlikuB;
    wiersz.Bity_na_piksel = 8 * rozmiarPlikuB / (info.wysokosc * info.szerokosc);
    [wiersz.MSE, wiersz.PSNR_dB, wiersz.SSIM, wiersz.MSE_ROI, wiersz.PSNR_ROI_dB] = ...
        deal(miary(1), miary(2), miary(3), miary(4), miary(5));
    % przeplywnosc strumienia bez narzutu sieciowego
    wiersz.Mbps_10 = rozmiarPlikuB * 8 * info.fps(1) / 1e6;
    wiersz.Mbps_30 = rozmiarPlikuB * 8 * info.fps(2) / 1e6;
    wiersz.Mbps_60 = rozmiarPlikuB * 8 * info.fps(3) / 1e6;
    wiersz.Liczba_defektow_COCO = info.liczbaWad;
end
