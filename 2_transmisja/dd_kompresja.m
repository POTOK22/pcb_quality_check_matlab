function [J, bajty, cel, czasy, S] = dd_kompresja(I, typ, q, katalogTmp, kanal, strumien, idObrazu)
% Tor transmisji obrazu: koder -> [kanal z ramkowaniem] -> dekoder.
% Koduje obraz I wybranym formatem, dekoduje go po "odbiorze" i zwraca
% obraz J oraz rozmiar zakodowanego pliku [B].
%   typ: 'JPEG' (q = Quality), 'PNG_ponowny', 'TIFF_brak_kompresji', 'TIFF_LZW'
% czasy: [kodowanie, dekodowanie] w sekundach (razem z zapisem/odczytem pliku)
% kanal (opcjonalnie, cfg.KANAL): gdy podany i WLACZ = true, bajty pliku przechodza
% przez dd_kanal (ramki, CRC-32, bledy, utrata, ARQ), a dekoder czyta plik
% odebrany. S: statystyki kanalu + dekodowanie_ok ([] bez kanalu).
% Bez argumentu kanal dziala dokladnie jak wczesniej (dd_przetworz_obraz).
    if nargin < 5, kanal = []; end
    if nargin < 6, strumien = []; end
    if nargin < 7, idObrazu = 0; end
    doZapisu = I;
    switch typ
        case 'JPEG'
            cel = fullfile(katalogTmp, 'proba.jpg');
            if isa(I, 'uint16')
                doZapisu = uint8(round(double(I) / 257));
            end
            arg = {'jpg', 'Quality', q};
        case 'PNG_ponowny'
            cel = fullfile(katalogTmp, 'proba.png');
            arg = {'png'};
        case 'TIFF_brak_kompresji'
            cel = fullfile(katalogTmp, 'proba.tif');
            arg = {'tif', 'Compression', 'none'};
        case 'TIFF_LZW'
            cel = fullfile(katalogTmp, 'proba.tif');
            arg = {'tif', 'Compression', 'lzw'};
        otherwise
            error('Nieznany typ kompresji: %s', typ);
    end
    t = tic;
    imwrite(doZapisu, cel, arg{:});
    czasy = toc(t);
    d = dir(cel);
    bajty = d.bytes;

    S = [];
    zKanalem = ~isempty(kanal) && kanal.WLACZ;
    if zKanalem
        fid = fopen(cel, 'r');  dane = fread(fid, Inf, '*uint8');  fclose(fid);
        [odebrane, S] = dd_kanal(dane, kanal, strumien, idObrazu);
        [~, nazwa, ext] = fileparts(cel);
        cel = fullfile(katalogTmp, [nazwa '_odebrany' ext]);
        fid = fopen(cel, 'w');  fwrite(fid, odebrane, 'uint8');  fclose(fid);
    end

    t = tic;
    if zKanalem
        % plik moze byc uszkodzony (bez ARQ): dekoder nie moze zatrzymac badania
        S.dekodowanie_ok = true;
        try
            J = imread(cel);
            if ~isequal(size(J), size(doZapisu)), error('zly rozmiar'); end
        catch
            J = zeros(size(doZapisu), 'like', doZapisu);
            S.dekodowanie_ok = false;
        end
    else
        J = imread(cel);
    end
    czasy(2) = toc(t);
    if strcmp(typ, 'JPEG') && isa(I, 'uint16')
        J = uint16(double(J) * 257);
    end
end
