function dd_raport(T, S, A, J, qKompromis, n, cfg, katalogWynikow)
% Zapis wynikow: CSV, XLSX, wykresy PNG i README.
    writetable(T, fullfile(katalogWynikow, 'wyniki_szczegolowe.csv'));
    writetable(S, fullfile(katalogWynikow, 'statystyka.csv'));
    writetable(A, fullfile(katalogWynikow, 'kompromis_JPEG.csv'));
    try
        xlsx = fullfile(katalogWynikow, 'DefectDet_wyniki.xlsx');
        writetable(T, xlsx, 'Sheet', 'Pomiary');
        writetable(S, xlsx, 'Sheet', 'Statystyka');
        writetable(A, xlsx, 'Sheet', 'Kompromis');
    catch ME
        warning('Nie mozna zapisac XLSX: %s. Wyniki CSV sa dostepne.', ME.message);
    end

    if ~isempty(J)
        q = J.JPEG_Q;
        rysuj(q, J.Rozmiar_sredni_KiB, J.Rozmiar_std_KiB, ...
            'Jakosc JPEG (Quality)', 'Sredni rozmiar [KiB]', ...
            'Rozmiar pliku a jakosc JPEG', fullfile(katalogWynikow, '01_rozmiar_JPEG.png'));
        rysuj(q, J.PSNR_sredni_dB, J.PSNR_std_dB, ...
            'Jakosc JPEG (Quality)', 'PSNR [dB]', ...
            'Jakosc obrazu a kompresja JPEG', fullfile(katalogWynikow, '02_PSNR_JPEG.png'));
        if any(isfinite(J.SSIM_sredni))
            rysuj(q, J.SSIM_sredni, J.SSIM_std, ...
                'Jakosc JPEG (Quality)', 'SSIM [-]', ...
                'SSIM a kompresja JPEG', fullfile(katalogWynikow, '03_SSIM_JPEG.png'));
        end
        rysuj(q, J.Mbps30_srednio, J.Mbps30_std, ...
            'Jakosc JPEG (Quality)', 'Przeplywnosc 30 FPS [Mb/s]', ...
            'Przeplywnosc a jakosc JPEG', fullfile(katalogWynikow, '04_Mbps30_JPEG.png'));
        if any(isfinite(J.PSNR_ROI_sredni_dB))
            rysuj(q, J.PSNR_ROI_sredni_dB, J.PSNR_ROI_std_dB, ...
                'Jakosc JPEG (Quality)', 'PSNR obszarow defektow [dB]', ...
                'PSNR lokalny - prostokaty COCO', fullfile(katalogWynikow, '05_PSNR_ROI_JPEG.png'));
        end
    end

    rysujFormaty(S, fullfile(katalogWynikow, '06_formaty_rozmiar.png'));
    if height(A) >= 2
        rysujZaleznosc(A.Rozmiar_sredni_KiB, A.PSNR_sredni_dB, ...
            A.JPEG_Q, 'Sredni rozmiar [KiB]', ...
            'PSNR a rozmiar pliku (JPEG)', ...
            fullfile(katalogWynikow, '07_PSNR_rozmiar.png'), NaN);
        rysujZaleznosc(A.Mbps30_srednio, A.PSNR_sredni_dB, ...
            A.JPEG_Q, 'Przeplywnosc 30 FPS [Mb/s]', ...
            'Kompromis jakosc - przeplywnosc (JPEG)', ...
            fullfile(katalogWynikow, '08_PSNR_Mbps30.png'), qKompromis);
        if height(A) >= 3
            rysujPrzyrost(A, fullfile(katalogWynikow, '09_przyrost_PSNR.png'));
        end
    end

    fid = fopen(fullfile(katalogWynikow, 'README_wyniki.txt'), 'w');
    if fid > 0
        fprintf(fid, 'DefectDet - kompresja obrazow PCB\n');
        fprintf(fid, 'Obrazy: %d | JPEG: %s\n', n, num2str(cfg.JAKOSCI_JPEG));
        fprintf(fid, 'Referencja: piksele oryginalnych PNG (bez gwarancji historii akwizycji).\n');
        fprintf(fid, 'Rozmiary w KiB (1024 B), przeplywnosc w Mb/s (1e6 bit/s).\n');
        fprintf(fid, 'Przeplywnosc liczona bez narzutu sieciowego przy 30 FPS.\n');
        fprintf(fid, 'Punkt kompromisu wyznaczono z normalizowanych PSNR i przeplywnosci.\n');
        fprintf(fid, 'Wskaznik kompromisu = norm(PSNR) - norm(Mbps).\n');
        fprintf(fid, 'Nie jest to prog wykrywalnosci uszkodzen.\n');
        fprintf(fid, 'PSNR ROI: prostokaty COCO, jesli dostepne.\n');
        if ~isnan(qKompromis)
            fprintf(fid, 'Wskazany JPEG Quality: %g\n', qKompromis);
        end
        fclose(fid);
    end
end

function rysuj(x, y, odch, etX, etY, tytul, plik)
    f = figure('Visible', 'off', 'Color', 'w'); jasnyMotyw(f);
    errorbar(x, y, odch, '-o', 'LineWidth', 1.4, 'MarkerSize', 5);
    xlabel(etX); ylabel(etY); title(tytul);
    xticks(x); grid on;
    saveas(f, plik); close(f);
end

function rysujFormaty(S, plik)
    idx = S.Liczba > 0 & isfinite(S.Rozmiar_sredni_KiB);
    D = S(idx, :);
    nazwy = strings(height(D), 1);
    for k = 1:height(D)
        if D.Wariant(k) == "JPEG"
            nazwy(k) = sprintf('JPEG %g', D.JPEG_Q(k));
        else
            nazwy(k) = D.Wariant(k);
        end
    end
    [r, kol] = sort(D.Rozmiar_sredni_KiB, 'ascend');
    nazwy = nazwy(kol);
    f = figure('Visible','off','Color','w','Position',[100 100 900 650]); jasnyMotyw(f);
    barh(r);
    yticks(1:numel(r)); yticklabels(nazwy); set(gca, 'TickLabelInterpreter', 'none', 'Position', [0.21 0.1 0.74 0.83]); set(gca, 'YDir', 'reverse');
    xlabel('Sredni rozmiar [KiB]'); title('Porownanie formatow i jakosci JPEG');
    grid on;
    saveas(f, plik); close(f);
end

function rysujZaleznosc(x, y, q, etX, tytul, plik, qWskazany)
    f = figure('Visible','off','Color','w'); jasnyMotyw(f);
    plot(x, y, '-o', 'LineWidth', 1.5, 'MarkerSize', 6);
    hold on;
    for k = 1:numel(q)
        text(x(k), y(k), sprintf('  %g', q(k)), 'FontSize', 9);
    end
    idx = find(q == qWskazany, 1);
    if ~isempty(idx)
        plot(x(idx), y(idx), 'rp', 'MarkerSize', 13, 'MarkerFaceColor', 'r');
    end
    xlabel(etX); ylabel('Sredni PSNR [dB]'); title(tytul);
    grid on; saveas(f, plik); close(f);
end

function rysujPrzyrost(A, plik)
    f = figure('Visible','off','Color','w'); jasnyMotyw(f);
    plot(A.JPEG_Q(2:end), A.dB_na_100_Mbps(2:end), '-o', ...
        'LineWidth',1.5,'MarkerSize',6);
    xlabel('Jakosc JPEG (Quality)');
    ylabel('Przyrost PSNR [dB / 100 Mb/s]');
    title('Korzysc z dodatkowej przeplywnosci');
    grid on; xticks(A.JPEG_Q(2:end));
    saveas(f, plik); close(f);
end

function jasnyMotyw(f)
% Ciemny motyw systemu dawal jasne napisy na bialym tle (od R2025a).
    if exist('theme', 'file') || exist('theme', 'builtin')
        try, theme(f, 'light'); catch, end
    end
end
