function dd_raport(pomiary, statystyka, kompromis, statystykaJpeg, jakoscKompromisu, liczbaObrazow, cfg, katalogWynikow)
% Zapis wynikow: CSV, XLSX, wykresy PNG i README.
    writetable(pomiary, fullfile(katalogWynikow, 'wyniki_szczegolowe.csv'));
    writetable(statystyka, fullfile(katalogWynikow, 'statystyka.csv'));
    writetable(kompromis, fullfile(katalogWynikow, 'kompromis_JPEG.csv'));
    try
        plikXlsx = fullfile(katalogWynikow, 'DefectDet_wyniki.xlsx');
        writetable(pomiary, plikXlsx, 'Sheet', 'Pomiary');
        writetable(statystyka, plikXlsx, 'Sheet', 'Statystyka');
        writetable(kompromis, plikXlsx, 'Sheet', 'Kompromis');
    catch ME
        warning('Nie mozna zapisac XLSX: %s. Wyniki CSV sa dostepne.', ME.message);
    end

    if ~isempty(statystykaJpeg)
        jakosci = statystykaJpeg.JPEG_Q;
        rysuj(jakosci, statystykaJpeg.Rozmiar_sredni_KiB, statystykaJpeg.Rozmiar_std_KiB, ...
            'Jakosc JPEG (Quality)', 'Sredni rozmiar [KiB]', ...
            'Rozmiar pliku a jakosc JPEG', fullfile(katalogWynikow, '01_rozmiar_JPEG.png'));
        rysuj(jakosci, statystykaJpeg.PSNR_sredni_dB, statystykaJpeg.PSNR_std_dB, ...
            'Jakosc JPEG (Quality)', 'PSNR [dB]', ...
            'Jakosc obrazu a kompresja JPEG', fullfile(katalogWynikow, '02_PSNR_JPEG.png'));
        if any(isfinite(statystykaJpeg.SSIM_sredni))
            rysuj(jakosci, statystykaJpeg.SSIM_sredni, statystykaJpeg.SSIM_std, ...
                'Jakosc JPEG (Quality)', 'SSIM [-]', ...
                'SSIM a kompresja JPEG', fullfile(katalogWynikow, '03_SSIM_JPEG.png'));
        end
        rysuj(jakosci, statystykaJpeg.Mbps30_srednio, statystykaJpeg.Mbps30_std, ...
            'Jakosc JPEG (Quality)', 'Przeplywnosc 30 FPS [Mb/s]', ...
            'Przeplywnosc a jakosc JPEG', fullfile(katalogWynikow, '04_Mbps30_JPEG.png'));
        if any(isfinite(statystykaJpeg.PSNR_ROI_sredni_dB))
            rysuj(jakosci, statystykaJpeg.PSNR_ROI_sredni_dB, statystykaJpeg.PSNR_ROI_std_dB, ...
                'Jakosc JPEG (Quality)', 'PSNR obszarow defektow [dB]', ...
                'PSNR lokalny - prostokaty COCO', fullfile(katalogWynikow, '05_PSNR_ROI_JPEG.png'));
        end
    end

    rysujFormaty(statystyka, fullfile(katalogWynikow, '06_formaty_rozmiar.png'));
    if height(kompromis) >= 2
        rysujZaleznosc(kompromis.Rozmiar_sredni_KiB, kompromis.PSNR_sredni_dB, ...
            kompromis.JPEG_Q, 'Sredni rozmiar [KiB]', ...
            'PSNR a rozmiar pliku (JPEG)', ...
            fullfile(katalogWynikow, '07_PSNR_rozmiar.png'), NaN);
        rysujZaleznosc(kompromis.Mbps30_srednio, kompromis.PSNR_sredni_dB, ...
            kompromis.JPEG_Q, 'Przeplywnosc 30 FPS [Mb/s]', ...
            'Kompromis jakosc - przeplywnosc (JPEG)', ...
            fullfile(katalogWynikow, '08_PSNR_Mbps30.png'), jakoscKompromisu);
        if height(kompromis) >= 3
            rysujPrzyrost(kompromis, fullfile(katalogWynikow, '09_przyrost_PSNR.png'));
        end
    end

    idPliku = fopen(fullfile(katalogWynikow, 'README_wyniki.txt'), 'w');
    if idPliku > 0
        fprintf(idPliku, 'DefectDet - kompresja obrazow PCB\n');
        fprintf(idPliku, 'Obrazy: %d | JPEG: %s\n', liczbaObrazow, num2str(cfg.JAKOSCI_JPEG));
        fprintf(idPliku, 'Referencja: piksele oryginalnych PNG (bez gwarancji historii akwizycji).\n');
        fprintf(idPliku, 'Rozmiary w KiB (1024 B), przeplywnosc w Mb/s (1e6 bit/s).\n');
        fprintf(idPliku, 'Przeplywnosc liczona bez narzutu sieciowego przy 30 FPS.\n');
        fprintf(idPliku, 'Punkt kompromisu wyznaczono z normalizowanych PSNR i przeplywnosci.\n');
        fprintf(idPliku, 'Wskaznik kompromisu = norm(PSNR) - norm(Mbps).\n');
        fprintf(idPliku, 'Nie jest to prog wykrywalnosci uszkodzen.\n');
        fprintf(idPliku, 'PSNR ROI: prostokaty COCO, jesli dostepne.\n');
        if ~isnan(jakoscKompromisu)
            fprintf(idPliku, 'Wskazany JPEG Quality: %g\n', jakoscKompromisu);
        end
        fclose(idPliku);
    end
end

function rysuj(x, y, odchylenie, opisOsiX, opisOsiY, tytul, plik)
    rysunek = figure('Visible', 'off', 'Color', 'w'); jasnyMotyw(rysunek);
    errorbar(x, y, odchylenie, '-o', 'LineWidth', 1.4, 'MarkerSize', 5);
    xlabel(opisOsiX); ylabel(opisOsiY); title(tytul);
    xticks(x); grid on;
    saveas(rysunek, plik); close(rysunek);
end

function rysujFormaty(statystyka, plik)
    wybrane = statystyka.Liczba > 0 & isfinite(statystyka.Rozmiar_sredni_KiB);
    wiersze = statystyka(wybrane, :);
    etykiety = strings(height(wiersze), 1);
    for nrWiersza = 1:height(wiersze)
        if wiersze.Wariant(nrWiersza) == "JPEG"
            etykiety(nrWiersza) = sprintf('JPEG %g', wiersze.JPEG_Q(nrWiersza));
        else
            etykiety(nrWiersza) = wiersze.Wariant(nrWiersza);
        end
    end
    [rozmiary, kolejnosc] = sort(wiersze.Rozmiar_sredni_KiB, 'ascend');
    etykiety = etykiety(kolejnosc);
    rysunek = figure('Visible','off','Color','w','Position',[100 100 900 650]); jasnyMotyw(rysunek);
    barh(rozmiary);
    yticks(1:numel(rozmiary)); yticklabels(etykiety);
    set(gca, 'TickLabelInterpreter', 'none', 'Position', [0.21 0.1 0.74 0.83]); set(gca, 'YDir', 'reverse');
    xlabel('Sredni rozmiar [KiB]'); title('Porownanie formatow i jakosci JPEG');
    grid on;
    saveas(rysunek, plik); close(rysunek);
end

function rysujZaleznosc(x, y, jakosci, opisOsiX, tytul, plik, jakoscWskazana)
    rysunek = figure('Visible','off','Color','w'); jasnyMotyw(rysunek);
    plot(x, y, '-o', 'LineWidth', 1.5, 'MarkerSize', 6);
    hold on;
    for nrPunktu = 1:numel(jakosci)
        text(x(nrPunktu), y(nrPunktu), sprintf('  %g', jakosci(nrPunktu)), 'FontSize', 9);
    end
    indeksWskazanej = find(jakosci == jakoscWskazana, 1);
    if ~isempty(indeksWskazanej)
        plot(x(indeksWskazanej), y(indeksWskazanej), 'rp', 'MarkerSize', 13, 'MarkerFaceColor', 'r');
    end
    xlabel(opisOsiX); ylabel('Sredni PSNR [dB]'); title(tytul);
    grid on; saveas(rysunek, plik); close(rysunek);
end

function rysujPrzyrost(kompromis, plik)
    rysunek = figure('Visible','off','Color','w'); jasnyMotyw(rysunek);
    plot(kompromis.JPEG_Q(2:end), kompromis.dB_na_100_Mbps(2:end), '-o', ...
        'LineWidth',1.5,'MarkerSize',6);
    xlabel('Jakosc JPEG (Quality)');
    ylabel('Przyrost PSNR [dB / 100 Mb/s]');
    title('Korzysc z dodatkowej przeplywnosci');
    grid on; xticks(kompromis.JPEG_Q(2:end));
    saveas(rysunek, plik); close(rysunek);
end

function jasnyMotyw(rysunek)
% Ciemny motyw systemu dawal jasne napisy na bialym tle (od R2025a).
    if exist('theme', 'file') || exist('theme', 'builtin')
        try, theme(rysunek, 'light'); catch, end
    end
end
