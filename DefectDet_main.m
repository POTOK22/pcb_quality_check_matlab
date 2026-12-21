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
folderGlowny = dd_sciezki();
cfg = dd_konfiguracja();

%% 1. Dane: zdjecia PCB i adnotacje wad (COCO)
[pliki, folderObrazow] = dd_akwizycja(cfg);
if isempty(pliki), return; end
liczbaObrazow = numel(pliki);
prostokatyWad = dd_wczytaj_adnotacje(folderObrazow);
fprintf('Obrazy: %d, adnotacje COCO dla %d obrazow.\n', liczbaObrazow, prostokatyWad.Count);

katalogWynikow = fullfile(folderGlowny, cfg.FOLDER_WYNIKOW, ['DefectDet_wyniki_' datestr(now, 'yyyymmdd_HHMMSS')]);
katalogTymczasowy = fullfile(katalogWynikow, '_tmp');
katalogPrzykladow = fullfile(katalogWynikow, 'przyklady');
mkdir(katalogWynikow);  mkdir(katalogTymczasowy);
if cfg.ZAPISZ_PRZYKLADY, mkdir(katalogPrzykladow); end
fprintf('Wyniki: %s\n', katalogWynikow);

%% 2. Jakosc obrazu po kompresji: rozmiar, PSNR, SSIM, przeplywnosc
maSSIM = exist('ssim', 'file') == 2;
if ~maSSIM
    warning('Brak funkcji ssim (Image Processing Toolbox) - kolumna SSIM bedzie NaN.');
end
rekordy = cell(liczbaObrazow, 1);
for nrObrazu = 1:liczbaObrazow
    fprintf('[%d/%d] %s\n', nrObrazu, liczbaObrazow, pliki(nrObrazu).name);
    rekordy{nrObrazu} = dd_przetworz_obraz(pliki(nrObrazu), nrObrazu, prostokatyWad, maSSIM, cfg, katalogTymczasowy, katalogPrzykladow);
end
rekordy = vertcat(rekordy{:});
if isempty(rekordy)
    error('Nie przetworzono zadnego obrazu. Sprawdz folder obrazow.');
end
pomiary = struct2table(rekordy);
[statystyka, kompromis, statystykaJpeg, jakoscKompromisu] = dd_statystyka(pomiary, cfg);
dd_raport(pomiary, statystyka, kompromis, statystykaJpeg, jakoscKompromisu, liczbaObrazow, cfg, katalogWynikow);

%% 3. Detekcja wad (Etap 1) oraz wplyw kompresji i kanalu na detekcje (Etap 2)
plikModelu = fullfile(folderGlowny, cfg.PLIK_MODELU);
if cfg.DETEKCJA && ~exist(plikModelu, 'file')
    fprintf('Brak modelu detekcji - uruchom dd_trenuj_detektor(''images'').\n');
elseif cfg.DETEKCJA
    try
        zawartoscPliku = load(plikModelu);
        disp(dd_ocena_detekcji(folderObrazow, zawartoscPliku.model, "test", katalogWynikow));
        if cfg.ETAP2
            dd_etap2(folderObrazow, zawartoscPliku.model, cfg, katalogWynikow);
        end
    catch ME
        warning('Detekcja przerwana:\n%s', getReport(ME, 'extended', 'hyperlinks', 'off'));
    end
end

%% 4. Podsumowanie
try, rmdir(katalogTymczasowy, 's'); catch, end
fprintf('\nKONIEC. Wyniki zapisano w:\n%s\n', katalogWynikow);
if ~isnan(jakoscKompromisu)
    fprintf('Kompromis PSNR / przeplywnosc: JPEG Quality = %g\n', jakoscKompromisu);
end
disp(statystyka);
