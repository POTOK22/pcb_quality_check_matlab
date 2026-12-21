function [S, A, J, qKompromis] = dd_statystyka(T, cfg)
% Statystyka wariantow (srednia, odchylenie) i analiza kompromisu JPEG.
    grupaWariant = ["PNG_original"; repmat("JPEG", numel(cfg.JAKOSCI_JPEG), 1); ...
        "PNG_ponowny"; "TIFF_brak_kompresji"; "TIFF_LZW"];
    grupaQ = [NaN; cfg.JAKOSCI_JPEG(:); NaN(3,1)];
    S = repmat(pustyWierszStatystyki(), numel(grupaWariant), 1);

    for k = 1:numel(grupaWariant)
        idx = T.Wariant == grupaWariant(k);
        if grupaWariant(k) == "JPEG"
            idx = idx & T.JPEG_Q == grupaQ(k);
        end
        S(k).Wariant = grupaWariant(k);
        S(k).JPEG_Q = grupaQ(k);
        S(k).Liczba = sum(idx);
        [S(k).Rozmiar_sredni_KiB, S(k).Rozmiar_std_KiB] = statystyki(T.Rozmiar_KiB(idx));
        [S(k).PSNR_sredni_dB, S(k).PSNR_std_dB] = statystyki(T.PSNR_dB(idx));
        [S(k).SSIM_sredni, S(k).SSIM_std] = statystyki(T.SSIM(idx));
        [S(k).Mbps30_srednio, S(k).Mbps30_std] = statystyki(T.Mbps_30(idx));
        [S(k).PSNR_ROI_sredni_dB, S(k).PSNR_ROI_std_dB] = statystyki(T.PSNR_ROI_dB(idx));
        [S(k).Wsp_RAW_sredni, ~] = statystyki(T.Wsp_RAW(idx));
    end
    S = struct2table(S);

    J = sortrows(S(S.Wariant == "JPEG" & S.Liczba > 0, :), 'JPEG_Q');
    A = J(:, {'JPEG_Q','Liczba','Rozmiar_sredni_KiB','PSNR_sredni_dB', ...
        'SSIM_sredni','Mbps30_srednio'});
    A.Przyrost_Mbps30 = nan(height(A), 1);
    A.Przyrost_PSNR_dB = nan(height(A), 1);
    A.dB_na_100_Mbps = nan(height(A), 1);
    A.Wskaznik_kompromisu = nan(height(A), 1);
    A.Punkt_kompromisu = false(height(A), 1);
    qKompromis = NaN;
    if height(A) >= 2
        A.Przyrost_Mbps30(2:end) = diff(A.Mbps30_srednio);
        A.Przyrost_PSNR_dB(2:end) = diff(A.PSNR_sredni_dB);
        A.dB_na_100_Mbps(2:end) = 100 * A.Przyrost_PSNR_dB(2:end) ./ ...
            A.Przyrost_Mbps30(2:end);
    end
    if height(A) >= 3
        x = normalizuj(A.Mbps30_srednio);
        y = normalizuj(A.PSNR_sredni_dB);
        A.Wskaznik_kompromisu = y - x;
        if any(isfinite(A.Wskaznik_kompromisu))
            [~, k] = max(A.Wskaznik_kompromisu);
            A.Punkt_kompromisu(k) = true;
            qKompromis = A.JPEG_Q(k);
        end
    end
end

function [sr, odch] = statystyki(x)
    x = double(x);
    x = x(~isnan(x));
    if isempty(x)
        sr = NaN; odch = NaN;
    elseif all(isinf(x) & x > 0)
        sr = Inf; odch = 0;
    else
        x = x(isfinite(x));
        if isempty(x)
            sr = NaN; odch = NaN;
        else
            sr = mean(x); odch = std(x);
        end
    end
end

function R = pustyWierszStatystyki()
    R = struct('Wariant', "", 'JPEG_Q', NaN, 'Liczba', 0, ...
        'Rozmiar_sredni_KiB', NaN, 'Rozmiar_std_KiB', NaN, ...
        'PSNR_sredni_dB', NaN, 'PSNR_std_dB', NaN, ...
        'SSIM_sredni', NaN, 'SSIM_std', NaN, ...
        'Mbps30_srednio', NaN, 'Mbps30_std', NaN, ...
        'PSNR_ROI_sredni_dB', NaN, 'PSNR_ROI_std_dB', NaN, ...
        'Wsp_RAW_sredni', NaN);
end

function x = normalizuj(x)
    zakres = max(x) - min(x);
    if zakres <= 0 || ~all(isfinite(x))
        x = nan(size(x));
    else
        x = (x - min(x)) / zakres;
    end
end
