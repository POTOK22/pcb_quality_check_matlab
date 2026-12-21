 % DefectDet_main - wizyjna kontrola PCB: kompresja, kanal transmisji i detekcja wad
%
% Uruchom z folderu DefectDet. Parametry zmieniasz tylko w dd_konfiguracja.
% Foldery odpowiadaja blokom schematu architektury:
%   1_dane        dd_akwizycja (kamera), dd_wczytaj_adnotacje, dd_wczytaj_coco
%   2_transmisja  dd_kompresja (koder i dekoder), dd_kanal (ramki, CRC-32, ARQ),
%                 dd_transmisja (opoznienie wzgledem czasu cyklu)
%   3_detekcja    dd_detekcja, dd_decyzja (OK/NOK), dd_siec_detekcji,
%                 dd_trenuj_detektor, dd_iou
%   4_analiza     dd_przetworz_obraz, dd_statystyka         (PSNR, SSIM, przeplywnosc)
%                 dd_ocena_detekcji, dd_dopasuj             (detekcja wzgledem COCO)
%                 dd_etap2, dd_badanie_kompresji, dd_statystyka_detekcji
%   5_raport      dd_raport
% Testy: dd_test_kanalu (sam kanal), dd_test_zgodnosci (dwa ostatnie przebiegi).

clear; clc; close all;
korzen = dd_sciezki();
cfg = dd_konfiguracja();

%% 1. Dane: zdjecia PCB i adnotacje wad (COCO)
[pliki, folder] = dd_akwizycja(cfg);
if isempty(pliki), return; end
n = numel(pliki);
roi = dd_wczytaj_adnotacje(folder);
fprintf('Obrazy: %d, adnotacje COCO dla %d obrazow.\n', n, roi.Count);

katalog = fullfile(korzen, cfg.FOLDER_WYNIKOW, ['DefectDet_wyniki_' datestr(now, 'yyyymmdd_HHMMSS')]);
katalogTmp = fullfile(katalog, '_tmp');
katalogPrzykladow = fullfile(katalog, 'przyklady');
mkdir(katalog);  mkdir(katalogTmp);
if cfg.ZAPISZ_PRZYKLADY, mkdir(katalogPrzykladow); end
fprintf('Wyniki: %s\n', katalog);

%% 2. Jakosc obrazu po kompresji: rozmiar, PSNR, SSIM, przeplywnosc
maSSIM = exist('ssim', 'file') == 2;
if ~maSSIM
    warning('Brak funkcji ssim (Image Processing Toolbox) - kolumna SSIM bedzie NaN.');
end
wyniki = cell(n, 1);
for i = 1:n
    fprintf('[%d/%d] %s\n', i, n, pliki(i).name);
    wyniki{i} = dd_przetworz_obraz(pliki(i), i, roi, maSSIM, cfg, katalogTmp, katalogPrzykladow);
end
wyniki = vertcat(wyniki{:});
if isempty(wyniki)
    error('Nie przetworzono zadnego obrazu. Sprawdz folder obrazow.');
end
T = struct2table(wyniki);
[S, A, J, qKompromis] = dd_statystyka(T, cfg);
dd_raport(T, S, A, J, qKompromis, n, cfg, katalog);

%% 3. Detekcja wad (Etap 1) oraz wplyw kompresji i kanalu na detekcje (Etap 2)
plikModelu = fullfile(korzen, cfg.PLIK_MODELU);
if cfg.DETEKCJA && ~exist(plikModelu, 'file')
    fprintf('Brak modelu detekcji - uruchom dd_trenuj_detektor(''images'').\n');
elseif cfg.DETEKCJA
    try
        mdl = load(plikModelu);
        disp(dd_ocena_detekcji(folder, mdl.model, "test", katalog));
        if cfg.ETAP2
            dd_etap2(folder, mdl.model, cfg, katalog);
        end
    catch ME
        warning('Detekcja przerwana:\n%s', getReport(ME, 'extended', 'hyperlinks', 'off'));
    end
end

%% 4. Podsumowanie
try, rmdir(katalogTmp, 's'); catch, end
fprintf('\nKONIEC. Wyniki zapisano w:\n%s\n', katalog);
if ~isnan(qKompromis)
    fprintf('Kompromis PSNR / przeplywnosc: JPEG Quality = %g\n', qKompromis);
end
disp(S);
