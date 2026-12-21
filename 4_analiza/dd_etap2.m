function wynik = dd_etap2(folderObrazow, model, cfg, katalogWynikow, maksObrazow)
% Etap 2: wplyw kompresji i kanalu transmisji na detekcje wad.
%   1. dd_badanie_kompresji  - kazdy obraz testowy: koder -> kanal -> dekoder -> detekcja
%   2. dd_statystyka_detekcji - mAP50 i recall w funkcji Q, 95% CI, minimalne Q
%   3. dd_transmisja          - opoznienie inspekcji wzgledem czasu cyklu
% Zapisuje: decyzje_i_czasy.csv, detekcja_kompresja.csv, transmisja.csv,
% transmisja_zalecenia.csv, 10_detekcja_JPEG.png, 11_opoznienie.png.
% Samodzielnie (bez calego DefectDet_main):
%   dd_sciezki; m = load('dd_model_detekcji.mat');
%   dd_etap2('images', m.model, dd_konfiguracja(), 'wyniki_etap2')
    if nargin < 5, maksObrazow = Inf; end
    if ~exist(katalogWynikow, 'dir'), mkdir(katalogWynikow); end
    katalogTymczasowy = tempname;  mkdir(katalogTymczasowy);
    sprzataj = onCleanup(@() rmdir(katalogTymczasowy, 's')); %#ok<NASGU>

    badanie = dd_badanie_kompresji(folderObrazow, model, cfg, katalogTymczasowy, maksObrazow);
    [miaryDetekcji, minimalnaJakosc] = dd_statystyka_detekcji(badanie, cfg);
    [opoznienia, zalecenia] = dd_transmisja(badanie, cfg, minimalnaJakosc);

    writetable(badanie.pomiary, fullfile(katalogWynikow, 'decyzje_i_czasy.csv'));
    writetable(miaryDetekcji, fullfile(katalogWynikow, 'detekcja_kompresja.csv'));
    writetable(opoznienia, fullfile(katalogWynikow, 'transmisja.csv'));
    writetable(zalecenia, fullfile(katalogWynikow, 'transmisja_zalecenia.csv'));
    wykresy(miaryDetekcji, opoznienia, minimalnaJakosc, cfg, katalogWynikow);

    fprintf('\n===== ETAP 2: kompresja, kanal i detekcja =====\n');
    disp(miaryDetekcji(:, {'wariant','mAP50','recall','precision','d_mAP50_dol','d_recall_dol','plytki_NOK_proc','spelnia'}));
    if cfg.KANAL.WLACZ
        parametryKanalu = cfg.KANAL;
        pomiary = badanie.pomiary(badanie.pomiary.wariant ~= "oryginal", :);
        fprintf('Kanal: ramki %d B danych, BER %g, utrata ramek %g, ARQ %s\n', ...
            parametryKanalu.RAMKA_DANE, parametryKanalu.BER, parametryKanalu.P_UTRATY, string(parametryKanalu.ARQ));
        fprintf(['  narzut na linii %.2f %%, ramek odrzuconych przez CRC %d, utraconych %d, ' ...
            'powtorzonych %d, obrazow niekompletnych %d\n'], ...
            100*(sum(pomiary.bajty_linia)/sum(pomiary.bajty) - 1), sum(pomiary.odrzucone_crc), ...
            sum(pomiary.utracone), sum(pomiary.ramki_powtorzone), sum(~pomiary.kompletny));
    end
    fprintf('Minimalna jakosc JPEG (dopuszczalny spadek %.0f p.p.): Q = %g\n', 100*cfg.MARGINES_SPADKU, minimalnaJakosc);
    fprintf('Zalecany wariant dla czasu cyklu %.1f s:\n', cfg.CZAS_CYKLU_S);
    disp(zalecenia);
    wynik = struct('badanie', badanie, 'miaryDetekcji', miaryDetekcji, 'minimalnaJakosc', minimalnaJakosc, ...
        'opoznienia', opoznienia, 'zalecenia', zalecenia);
end

function wykresy(miaryDetekcji, opoznienia, minimalnaJakosc, cfg, katalogWynikow)
% Wykresy Etapu 2: miary detekcji w funkcji Q oraz skladowe opoznienia.
    wierszeJpeg = miaryDetekcji(2:end, :);
    rysunek = figure('Visible', 'off', 'Position', [0 0 900 560]); theme(rysunek, 'light'); hold on; grid on;
    kolory = [0 0.447 0.741; 0.85 0.325 0.098];
    uchwytySerii = gobjects(1, 2);  nazwyMiar = ["mAP50", "recall"];
    for nrMiary = 1:2
        wartosci = wierszeJpeg.(nazwyMiar(nrMiary));
        uchwytySerii(nrMiary) = errorbar(wierszeJpeg.Q + (nrMiary-1.5), wartosci, ...
            wartosci - wierszeJpeg.(nazwyMiar(nrMiary)+"_dol"), wierszeJpeg.(nazwyMiar(nrMiary)+"_gora") - wartosci, ...
            '-o', 'Color', kolory(nrMiary,:), 'LineWidth', 1.5, 'MarkerFaceColor', kolory(nrMiary,:));
        yline(miaryDetekcji.(nazwyMiar(nrMiary))(1), '--', 'Color', kolory(nrMiary,:));
    end
    if ~isnan(minimalnaJakosc)
        xline(minimalnaJakosc, 'k:', sprintf('Q_{min} = %g', minimalnaJakosc), 'LineWidth', 1.5);
    end
    ylim([0 1]); xlabel('Jakosc JPEG (Quality)'); ylabel('Wartosc miary [-]');
    title('Detekcja wad a kompresja JPEG (95% CI, linia przerywana = oryginal)');
    legend(uchwytySerii, {'mAP50', 'recall'}, 'Location', 'southeast');
    exportgraphics(rysunek, fullfile(katalogWynikow, '10_detekcja_JPEG.png'), 'Resolution', 150); close(rysunek);

    rysunek = figure('Visible', 'off', 'Position', [0 0 1200 480]); theme(rysunek, 'light');
    przeplywnosci = cfg.LACZE_MBPS;
    uklad = tiledlayout(rysunek, 1, numel(przeplywnosci));
    for przeplywnoscMbps = przeplywnosci
        osie = nexttile(uklad);  wiersze = opoznienia(opoznienia.lacze_Mbps == przeplywnoscMbps, :);
        bar(osie, categorical(wiersze.wariant, wiersze.wariant), ...
            [wiersze.kodowanie_ms, wiersze.przesyl_ms, wiersze.dekodowanie_ms, wiersze.detekcja_ms] / 1e3, 'stacked');
        yline(osie, cfg.CZAS_CYKLU_S, 'r--', 'czas cyklu', 'LineWidth', 1.5);
        title(osie, sprintf('%g Mb/s', przeplywnoscMbps)); ylabel(osie, 'Czas [s]'); grid(osie, 'on');
        set(osie, 'TickLabelInterpreter', 'none');
    end
    legenda = legend(osie, {'kodowanie', 'przesyl', 'dekodowanie', 'detekcja'}, 'Orientation', 'horizontal');
    legenda.Layout.Tile = 'south';
    title(uklad, 'Opoznienie inspekcji jednej plytki (mediany skladowych)');
    exportgraphics(rysunek, fullfile(katalogWynikow, '11_opoznienie.png'), 'Resolution', 150); close(rysunek);
end
