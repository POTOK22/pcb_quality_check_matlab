function W = dd_przetworz_obraz(plik, i, roi, maSSIM, cfg, katalogTmp, katalogPrzykladow)
% Jakosc jednego obrazu po kompresji (bez kanalu): oryginal PNG, JPEG(Q),
% PNG ponowny, TIFF bez kompresji, TIFF LZW.
% W: wektor rekordow (struktura), po jednym na wariant - patrz rekord() nizej.
    W = repmat(rekord(), 0, 1);
    src = fullfile(plik.folder, plik.name);

    try
        I = imread(src);
    catch ME
        warning('Nie mozna odczytac %s: %s', src, ME.message);
        return;
    end
    if ~(isa(I, 'uint8') || isa(I, 'uint16'))
        warning('Pominieto %s (oczekiwano uint8 lub uint16).', src);
        return;
    end
    if ~(ismatrix(I) || (ndims(I) == 3 && size(I,3) == 3))
        warning('Pominieto %s (obraz musi byc szary lub RGB).', src);
        return;
    end

    bajtyNaKanal = 1 + isa(I, 'uint16');
    info = struct('nazwa', string(plik.name), 'H', size(I,1), 'W', size(I,2), ...
        'C', size(I,3), 'bity', 8*bajtyNaKanal, 'rawB', double(numel(I)) * bajtyNaKanal, ...
        'origB', double(plik.bytes), 'fps', cfg.FPS, 'liczbaWad', 0);
    [maska, info.liczbaWad] = maskaWad(roi, plik.name, info.H, info.W);

    % referencja: oryginal PNG
    W(end+1,1) = rekord(info, 'PNG_original', NaN, info.origB, metryki(I, I, maska, maSSIM));

    przyklady = cfg.ZAPISZ_PRZYKLADY && i <= cfg.LICZBA_PRZYKLADOW;
    if przyklady
        copyfile(src, fullfile(katalogPrzykladow, sprintf('PCB_%02d_oryginal.png', i)));
    end

    % kompresja stratna JPEG
    for q = cfg.JAKOSCI_JPEG
        try
            [J, bajty, cel] = dd_kompresja(I, 'JPEG', q, katalogTmp);
            W(end+1,1) = rekord(info, 'JPEG', q, bajty, metryki(I, J, maska, maSSIM)); %#ok<AGROW>
            if przyklady && any(q == cfg.JAKOSCI_PRZYKLADOW)
                copyfile(cel, fullfile(katalogPrzykladow, sprintf('PCB_%02d_JPEG_Q%03d.jpg', i, q)));
            end
        catch ME
            warning('JPEG %s, Q=%d: %s', plik.name, q, ME.message);
        end
    end

    % formaty bezstratne
    for typ = ["PNG_ponowny", "TIFF_brak_kompresji", "TIFF_LZW"]
        try
            [J, bajty] = dd_kompresja(I, char(typ), NaN, katalogTmp);
            W(end+1,1) = rekord(info, char(typ), NaN, bajty, metryki(I, J, maska, maSSIM)); %#ok<AGROW>
        catch ME
            warning('%s / %s: %s', typ, plik.name, ME.message);
        end
    end
end

function m = metryki(I, J, maska, maSSIM)
% Jakosc J wzgledem referencji I: m = [MSE, PSNR, SSIM, MSE_ROI, PSNR_ROI].
% ROI = prostokaty wad z COCO (maska).
    if ~isequal(size(I), size(J))
        error('Wymiary obrazu i referencji sa rozne.');
    end
    maxVal = double(intmax(class(I)));
    D = double(I) - double(J);
    mse = mean(D(:).^2);
    if mse == 0
        psnrVal = Inf;  ssimVal = 1;
    else
        psnrVal = 10 * log10(maxVal^2 / mse);
        ssimVal = NaN;
        if maSSIM
            try
                s = nan(size(I,3), 1);
                for c = 1:size(I,3)
                    s(c) = ssim(J(:,:,c), I(:,:,c));
                end
                ssimVal = mean(s);
            catch
            end
        end
    end

    mseROI = NaN;  psnrROI = NaN;
    if any(maska(:))
        odch = D(repmat(maska, [1 1 size(I,3)]));
        mseROI = mean(odch.^2);
        if mseROI == 0, psnrROI = Inf;
        else, psnrROI = 10 * log10(maxVal^2 / mseROI);
        end
    end
    m = [mse, psnrVal, ssimVal, mseROI, psnrROI];
end

function [maska, ile] = maskaWad(mapa, nazwa, H, W)
% Maska logiczna H x W prostokatow wad z COCO dla danego obrazu.
    maska = false(H, W);
    ile = 0;
    klucz = lower(char(nazwa));
    if ~isKey(mapa, klucz), return; end
    b = mapa(klucz);
    ile = size(b, 1);
    for j = 1:ile
        x1 = max(1, floor(b(j,1)) + 1);   x2 = min(W, ceil(b(j,1) + b(j,3)));
        y1 = max(1, floor(b(j,2)) + 1);   y2 = min(H, ceil(b(j,2) + b(j,4)));
        if x1 <= x2 && y1 <= y2
            maska(y1:y2, x1:x2) = true;
        end
    end
end

function R = rekord(info, wariant, q, B, m)
% Jeden wiersz wyniku. Bez argumentow: pusty rekord (wzorzec pol).
% B: rozmiar po kodowaniu [B], m: wynik metryki().
    R = struct('Obraz', "", 'Wariant', "", 'JPEG_Q', NaN, ...
        'Szerokosc_px', NaN, 'Wysokosc_px', NaN, 'Kanaly', NaN, ...
        'Bity_na_kanal', NaN, 'PNG_zrodlowy_KiB', NaN, ...
        'Rozmiar_KiB', NaN, 'RAW_KiB', NaN, 'Wsp_RAW', NaN, ...
        'Wsp_PNG', NaN, 'Bity_na_piksel', NaN, 'MSE', NaN, ...
        'PSNR_dB', NaN, 'SSIM', NaN, 'Mbps_10', NaN, 'Mbps_30', NaN, ...
        'Mbps_60', NaN, 'Liczba_defektow_COCO', NaN, ...
        'MSE_ROI', NaN, 'PSNR_ROI_dB', NaN);
    if nargin == 0, return; end

    B = double(B);
    R.Obraz = info.nazwa;
    R.Wariant = string(wariant);
    R.JPEG_Q = q;
    R.Szerokosc_px = info.W;
    R.Wysokosc_px = info.H;
    R.Kanaly = info.C;
    R.Bity_na_kanal = info.bity;
    R.PNG_zrodlowy_KiB = info.origB / 1024;
    R.Rozmiar_KiB = B / 1024;
    R.RAW_KiB = info.rawB / 1024;
    R.Wsp_RAW = info.rawB / B;
    R.Wsp_PNG = info.origB / B;
    R.Bity_na_piksel = 8 * B / (info.H * info.W);
    [R.MSE, R.PSNR_dB, R.SSIM, R.MSE_ROI, R.PSNR_ROI_dB] = deal(m(1), m(2), m(3), m(4), m(5));
    % przeplywnosc strumienia bez narzutu sieciowego
    R.Mbps_10 = B * 8 * info.fps(1) / 1e6;
    R.Mbps_30 = B * 8 * info.fps(2) / 1e6;
    R.Mbps_60 = B * 8 * info.fps(3) / 1e6;
    R.Liczba_defektow_COCO = info.liczbaWad;
end
