function [obrazOdebrany, rozmiarPlikuB, sciezkaPliku, czasy, statystykiKanalu] = dd_kompresja( ...
        obraz, formatPliku, jakoscJpeg, katalogTymczasowy, parametryKanalu, strumienLosowy, idObrazu)
% Tor transmisji obrazu: koder -> [kanal z ramkowaniem] -> dekoder.
% Koduje obraz wybranym formatem, dekoduje go po "odbiorze" i zwraca
% obraz odebrany oraz rozmiar zakodowanego pliku [B].
%   formatPliku: 'JPEG' (jakoscJpeg = Quality), 'PNG_ponowny',
%                'TIFF_brak_kompresji', 'TIFF_LZW'
% czasy: [kodowanie, dekodowanie] w sekundach (razem z zapisem/odczytem pliku)
% parametryKanalu (opcjonalnie, cfg.KANAL): gdy podane i WLACZ = true, bajty pliku
% przechodza przez dd_kanal (ramki, CRC-32, bledy, utrata, ARQ), a dekoder czyta
% plik odebrany. statystykiKanalu: statystyki z dd_kanal + dekodowanie_ok
% ([] bez kanalu). Bez kanalu dziala dokladnie jak wczesniej (dd_przetworz_obraz).
    if nargin < 5, parametryKanalu = []; end
    if nargin < 6, strumienLosowy = []; end
    if nargin < 7, idObrazu = 0; end
    obrazDoZapisu = obraz;
    switch formatPliku
        case 'JPEG'
            sciezkaPliku = fullfile(katalogTymczasowy, 'proba.jpg');
            if isa(obraz, 'uint16')
                obrazDoZapisu = uint8(round(double(obraz) / 257));
            end
            argumentyZapisu = {'jpg', 'Quality', jakoscJpeg};
        case 'PNG_ponowny'
            sciezkaPliku = fullfile(katalogTymczasowy, 'proba.png');
            argumentyZapisu = {'png'};
        case 'TIFF_brak_kompresji'
            sciezkaPliku = fullfile(katalogTymczasowy, 'proba.tif');
            argumentyZapisu = {'tif', 'Compression', 'none'};
        case 'TIFF_LZW'
            sciezkaPliku = fullfile(katalogTymczasowy, 'proba.tif');
            argumentyZapisu = {'tif', 'Compression', 'lzw'};
        otherwise
            error('Nieznany format pliku: %s', formatPliku);
    end
    stoper = tic;
    imwrite(obrazDoZapisu, sciezkaPliku, argumentyZapisu{:});
    czasy = toc(stoper);
    infoPliku = dir(sciezkaPliku);
    rozmiarPlikuB = infoPliku.bytes;

    statystykiKanalu = [];
    zKanalem = ~isempty(parametryKanalu) && parametryKanalu.WLACZ;
    if zKanalem
        idPliku = fopen(sciezkaPliku, 'r');  bajtyPliku = fread(idPliku, Inf, '*uint8');  fclose(idPliku);
        [bajtyOdebrane, statystykiKanalu] = dd_kanal(bajtyPliku, parametryKanalu, strumienLosowy, idObrazu);
        [~, nazwaPliku, rozszerzenie] = fileparts(sciezkaPliku);
        sciezkaPliku = fullfile(katalogTymczasowy, [nazwaPliku '_odebrany' rozszerzenie]);
        idPliku = fopen(sciezkaPliku, 'w');  fwrite(idPliku, bajtyOdebrane, 'uint8');  fclose(idPliku);
    end

    stoper = tic;
    if zKanalem
        % plik moze byc uszkodzony (bez ARQ): dekoder nie moze zatrzymac badania
        statystykiKanalu.dekodowanie_ok = true;
        try
            obrazOdebrany = imread(sciezkaPliku);
            if ~isequal(size(obrazOdebrany), size(obrazDoZapisu)), error('zly rozmiar'); end
        catch
            obrazOdebrany = zeros(size(obrazDoZapisu), 'like', obrazDoZapisu);
            statystykiKanalu.dekodowanie_ok = false;
        end
    else
        obrazOdebrany = imread(sciezkaPliku);
    end
    czasy(2) = toc(stoper);
    if strcmp(formatPliku, 'JPEG') && isa(obraz, 'uint16')
        obrazOdebrany = uint16(double(obrazOdebrany) * 257);
    end
end
