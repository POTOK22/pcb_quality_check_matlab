function [statystyka, kompromis, statystykaJpeg, jakoscKompromisu] = dd_statystyka(pomiary, cfg)
% Statystyka wariantow (srednia, odchylenie) i analiza kompromisu JPEG.
% pomiary: tabela z dd_przetworz_obraz (wiersz = obraz x wariant)
    wariantGrupy = ["PNG_original"; repmat("JPEG", numel(cfg.JAKOSCI_JPEG), 1); ...
        "PNG_ponowny"; "TIFF_brak_kompresji"; "TIFF_LZW"];
    jakoscGrupy = [NaN; cfg.JAKOSCI_JPEG(:); NaN(3,1)];
    statystyka = repmat(pustyWierszStatystyki(), numel(wariantGrupy), 1);

    for nrGrupy = 1:numel(wariantGrupy)
        wybrane = pomiary.Wariant == wariantGrupy(nrGrupy);
        if wariantGrupy(nrGrupy) == "JPEG"
            wybrane = wybrane & pomiary.JPEG_Q == jakoscGrupy(nrGrupy);
        end
        statystyka(nrGrupy).Wariant = wariantGrupy(nrGrupy);
        statystyka(nrGrupy).JPEG_Q = jakoscGrupy(nrGrupy);
        statystyka(nrGrupy).Liczba = sum(wybrane);
        [statystyka(nrGrupy).Rozmiar_sredni_KiB, statystyka(nrGrupy).Rozmiar_std_KiB] = sredniaIOdchylenie(pomiary.Rozmiar_KiB(wybrane));
        [statystyka(nrGrupy).PSNR_sredni_dB, statystyka(nrGrupy).PSNR_std_dB] = sredniaIOdchylenie(pomiary.PSNR_dB(wybrane));
        [statystyka(nrGrupy).SSIM_sredni, statystyka(nrGrupy).SSIM_std] = sredniaIOdchylenie(pomiary.SSIM(wybrane));
        [statystyka(nrGrupy).Mbps30_srednio, statystyka(nrGrupy).Mbps30_std] = sredniaIOdchylenie(pomiary.Mbps_30(wybrane));
        [statystyka(nrGrupy).PSNR_ROI_sredni_dB, statystyka(nrGrupy).PSNR_ROI_std_dB] = sredniaIOdchylenie(pomiary.PSNR_ROI_dB(wybrane));
        [statystyka(nrGrupy).Wsp_RAW_sredni, ~] = sredniaIOdchylenie(pomiary.Wsp_RAW(wybrane));
    end
    statystyka = struct2table(statystyka);

    statystykaJpeg = sortrows(statystyka(statystyka.Wariant == "JPEG" & statystyka.Liczba > 0, :), 'JPEG_Q');
    kompromis = statystykaJpeg(:, {'JPEG_Q','Liczba','Rozmiar_sredni_KiB','PSNR_sredni_dB', ...
        'SSIM_sredni','Mbps30_srednio'});
    liczbaJakosci = height(kompromis);
    kompromis.Przyrost_Mbps30 = nan(liczbaJakosci, 1);
    kompromis.Przyrost_PSNR_dB = nan(liczbaJakosci, 1);
    kompromis.dB_na_100_Mbps = nan(liczbaJakosci, 1);
    kompromis.Wskaznik_kompromisu = nan(liczbaJakosci, 1);
    kompromis.Punkt_kompromisu = false(liczbaJakosci, 1);
    jakoscKompromisu = NaN;
    if liczbaJakosci >= 2
        kompromis.Przyrost_Mbps30(2:end) = diff(kompromis.Mbps30_srednio);
        kompromis.Przyrost_PSNR_dB(2:end) = diff(kompromis.PSNR_sredni_dB);
        kompromis.dB_na_100_Mbps(2:end) = 100 * kompromis.Przyrost_PSNR_dB(2:end) ./ ...
            kompromis.Przyrost_Mbps30(2:end);
    end
    if liczbaJakosci >= 3
        przeplywnoscZnormalizowana = normalizuj(kompromis.Mbps30_srednio);
        psnrZnormalizowany = normalizuj(kompromis.PSNR_sredni_dB);
        kompromis.Wskaznik_kompromisu = psnrZnormalizowany - przeplywnoscZnormalizowana;
        if any(isfinite(kompromis.Wskaznik_kompromisu))
            [~, indeksNajlepszego] = max(kompromis.Wskaznik_kompromisu);
            kompromis.Punkt_kompromisu(indeksNajlepszego) = true;
            jakoscKompromisu = kompromis.JPEG_Q(indeksNajlepszego);
        end
    end
end

function [srednia, odchylenie] = sredniaIOdchylenie(wartosci)
% Pomija NaN; same +Inf (obraz identyczny z oryginalem) daje Inf i odchylenie 0.
    wartosci = double(wartosci);
    wartosci = wartosci(~isnan(wartosci));
    if isempty(wartosci)
        srednia = NaN; odchylenie = NaN;
    elseif all(isinf(wartosci) & wartosci > 0)
        srednia = Inf; odchylenie = 0;
    else
        wartosci = wartosci(isfinite(wartosci));
        if isempty(wartosci)
            srednia = NaN; odchylenie = NaN;
        else
            srednia = mean(wartosci); odchylenie = std(wartosci);
        end
    end
end

function wiersz = pustyWierszStatystyki()
    wiersz = struct('Wariant', "", 'JPEG_Q', NaN, 'Liczba', 0, ...
        'Rozmiar_sredni_KiB', NaN, 'Rozmiar_std_KiB', NaN, ...
        'PSNR_sredni_dB', NaN, 'PSNR_std_dB', NaN, ...
        'SSIM_sredni', NaN, 'SSIM_std', NaN, ...
        'Mbps30_srednio', NaN, 'Mbps30_std', NaN, ...
        'PSNR_ROI_sredni_dB', NaN, 'PSNR_ROI_std_dB', NaN, ...
        'Wsp_RAW_sredni', NaN);
end

function wartosci = normalizuj(wartosci)
% Skalowanie do przedzialu [0, 1]
    zakres = max(wartosci) - min(wartosci);
    if zakres <= 0 || ~all(isfinite(wartosci))
        wartosci = nan(size(wartosci));
    else
        wartosci = (wartosci - min(wartosci)) / zakres;
    end
end
