function wynik = dd_etap2(folder, model, cfg, katalog, maxObrazow)
% Etap 2: wplyw kompresji i kanalu transmisji na detekcje wad.
%   1. dd_badanie_kompresji  - kazdy obraz testowy: koder -> kanal -> dekoder -> detekcja
%   2. dd_statystyka_detekcji - mAP50 i recall w funkcji Q, 95% CI, minimalne Q
%   3. dd_transmisja          - opoznienie inspekcji wzgledem czasu cyklu
% Zapisuje: decyzje_i_czasy.csv, detekcja_kompresja.csv, transmisja.csv,
% transmisja_zalecenia.csv, 10_detekcja_JPEG.png, 11_opoznienie.png.
% Samodzielnie (bez calego DefectDet_main):
%   dd_sciezki; m = load('dd_model_detekcji.mat');
%   dd_etap2('images', m.model, dd_konfiguracja(), 'wyniki_etap2')
    if nargin < 5, maxObrazow = Inf; end
    if ~exist(katalog, 'dir'), mkdir(katalog); end
    tmp = tempname;  mkdir(tmp);
    sprzataj = onCleanup(@() rmdir(tmp, 's')); %#ok<NASGU>

    B = dd_badanie_kompresji(folder, model, cfg, tmp, maxObrazow);
    [K, qMin] = dd_statystyka_detekcji(B, cfg);
    [X, Z] = dd_transmisja(B, cfg, qMin);

    writetable(B.pomiary, fullfile(katalog, 'decyzje_i_czasy.csv'));
    writetable(K, fullfile(katalog, 'detekcja_kompresja.csv'));
    writetable(X, fullfile(katalog, 'transmisja.csv'));
    writetable(Z, fullfile(katalog, 'transmisja_zalecenia.csv'));
    wykresy(K, X, qMin, cfg, katalog);

    fprintf('\n===== ETAP 2: kompresja, kanal i detekcja =====\n');
    disp(K(:, {'wariant','mAP50','recall','precision','d_mAP50_dol','d_recall_dol','plytki_NOK_proc','spelnia'}));
    if cfg.KANAL.WLACZ
        k = cfg.KANAL;
        p = B.pomiary(B.pomiary.wariant ~= "oryginal", :);
        fprintf('Kanal: ramki %d B danych, BER %g, utrata ramek %g, ARQ %s\n', ...
            k.RAMKA_DANE, k.BER, k.P_UTRATY, string(k.ARQ));
        fprintf(['  narzut na linii %.2f %%, ramek odrzuconych przez CRC %d, utraconych %d, ' ...
            'powtorzonych %d, obrazow niekompletnych %d\n'], ...
            100*(sum(p.bajty_linia)/sum(p.bajty) - 1), sum(p.odrzucone_crc), ...
            sum(p.utracone), sum(p.ramki_powtorzone), sum(~p.kompletny));
    end
    fprintf('Minimalna jakosc JPEG (dopuszczalny spadek %.0f p.p.): Q = %g\n', 100*cfg.MARGINES_SPADKU, qMin);
    fprintf('Zalecany wariant dla czasu cyklu %.1f s:\n', cfg.CZAS_CYKLU_S);
    disp(Z);
    wynik = struct('B', B, 'K', K, 'qMin', qMin, 'X', X, 'Z', Z);
end

function wykresy(K, X, qMin, cfg, katalog)
% Wykresy Etapu 2: miary detekcji w funkcji Q oraz skladowe opoznienia.
    J = K(2:end, :);
    f = figure('Visible', 'off', 'Position', [0 0 900 560]); theme(f, 'light'); hold on; grid on;
    kol = [0 0.447 0.741; 0.85 0.325 0.098];
    h = gobjects(1, 2);  mi = ["mAP50", "recall"];
    for j = 1:2
        y = J.(mi(j));
        h(j) = errorbar(J.Q + (j-1.5), y, y - J.(mi(j)+"_dol"), J.(mi(j)+"_gora") - y, ...
            '-o', 'Color', kol(j,:), 'LineWidth', 1.5, 'MarkerFaceColor', kol(j,:));
        yline(K.(mi(j))(1), '--', 'Color', kol(j,:));
    end
    if ~isnan(qMin), xline(qMin, 'k:', sprintf('Q_{min} = %g', qMin), 'LineWidth', 1.5); end
    ylim([0 1]); xlabel('Jakosc JPEG (Quality)'); ylabel('Wartosc miary [-]');
    title('Detekcja wad a kompresja JPEG (95% CI, linia przerywana = oryginal)');
    legend(h, {'mAP50', 'recall'}, 'Location', 'southeast');
    exportgraphics(f, fullfile(katalog, '10_detekcja_JPEG.png'), 'Resolution', 150); close(f);

    f = figure('Visible', 'off', 'Position', [0 0 1200 480]); theme(f, 'light');
    L = cfg.LACZE_MBPS;
    tl = tiledlayout(f, 1, numel(L));
    for r = L
        ax = nexttile(tl);  a = X(X.lacze_Mbps == r, :);
        bar(ax, categorical(a.wariant, a.wariant), ...
            [a.kodowanie_ms, a.przesyl_ms, a.dekodowanie_ms, a.detekcja_ms] / 1e3, 'stacked');
        yline(ax, cfg.CZAS_CYKLU_S, 'r--', 'czas cyklu', 'LineWidth', 1.5);
        title(ax, sprintf('%g Mb/s', r)); ylabel(ax, 'Czas [s]'); grid(ax, 'on');
        set(ax, 'TickLabelInterpreter', 'none');
    end
    lg = legend(ax, {'kodowanie', 'przesyl', 'dekodowanie', 'detekcja'}, 'Orientation', 'horizontal');
    lg.Layout.Tile = 'south';
    title(tl, 'Opoznienie inspekcji jednej plytki (mediany skladowych)');
    exportgraphics(f, fullfile(katalog, '11_opoznienie.png'), 'Resolution', 150); close(f);
end
