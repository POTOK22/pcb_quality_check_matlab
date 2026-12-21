function [X, Z] = dd_transmisja(B, cfg, qMin)
% Model opoznienia inspekcji jednej plytki:
%   T = kodowanie + przesyl + opoznienie sieci + dekodowanie + detekcja
%   przesyl = 8 * bajty na linii / (przeplywnosc lacza * sprawnosc protokolu)
%   opoznienie sieci = (1 + 2 * rundy retransmisji) * OPOZNIENIE_SIECI_S
% Bajty na linii z dd_kanal: plik + naglowki i CRC ramek + ramki powtorzone
% (bez kanalu: sam plik). Kazda runda ARQ to zgloszenie braku i ponowne
% wyslanie, czyli dodatkowo dwa razy opoznienie sieci.
% Czasy kodowania, dekodowania i detekcji sa ZMIERZONE na tym komputerze,
% a przesyl jest LICZONY. RAW: dane bez kodowania (czasy kodeka = 0).
% X: tabela wariant x lacze. Z: zalecany wariant dla kazdego lacza.
    p = B.pomiary(B.pomiary.wariant ~= "oryginal", :);
    raw = p.wariant == "RAW";
    p.t_kod_s(raw) = 0;  p.t_dekod_s(raw) = 0;
    % Czas detekcji nie zalezy od Q (ten sam rozmiar obrazu), wiec dla kazdego
    % obrazu bierzemy mediane z wariantow - inaczej szum pomiaru wybieralby wariant.
    for i = unique(p.obraz).'
        p.t_detekcja_s(p.obraz == i) = median(p.t_detekcja_s(p.obraz == i));
    end
    war = unique(p.wariant, 'stable');
    X = table();
    for r = cfg.LACZE_MBPS
        for w = war.'
            a = p(p.wariant == w, :);
            tPrz = 8 * a.bajty_linia / (r * 1e6 * cfg.SPRAWNOSC_PROTOKOLU);
            tSieci = cfg.OPOZNIENIE_SIECI_S * (1 + 2 * a.rundy_retransmisji);
            T = a.t_kod_s + tPrz + tSieci + a.t_dekod_s + a.t_detekcja_s;
            pt = prctile(T, 95);
            X = [X; table(r, w, a.Q(1), mean(a.bajty)/1024, ...
                100*mean(a.bajty_linia ./ a.bajty - 1), mean(a.ramki_powtorzone), ...
                sum(~a.kompletny), 1e3*median(a.t_kod_s), ...
                1e3*median(tPrz), 1e3*median(a.t_dekod_s), 1e3*median(a.t_detekcja_s), ...
                1e3*median(T), 1e3*pt, pt <= cfg.CZAS_CYKLU_S, ...
                ((w == "RAW" || w == "PNG") && all(a.kompletny)) || a.Q(1) >= qMin, 'VariableNames', ...
                {'lacze_Mbps','wariant','Q','rozmiar_KiB','narzut_linii_proc','ramki_powtorzone', ...
                'obrazy_niekompletne','kodowanie_ms','przesyl_ms', ...
                'dekodowanie_ms','detekcja_ms','razem_mediana_ms','razem_p95_ms', ...
                'miesci_sie_w_cyklu','detekcja_utrzymana'})]; %#ok<AGROW>
        end
    end
    Z = table();
    for r = cfg.LACZE_MBPS
        a = X(X.lacze_Mbps == r & X.detekcja_utrzymana & X.miesci_sie_w_cyklu, :);
        if isempty(a)
            Z = [Z; table(r, "brak", NaN, NaN, 'VariableNames', {'lacze_Mbps','zalecany','razem_p95_ms','zapas_ms'})]; %#ok<AGROW>
        else
            [~, k] = min(a.razem_mediana_ms);
            Z = [Z; table(r, a.wariant(k), a.razem_p95_ms(k), 1e3*cfg.CZAS_CYKLU_S - a.razem_p95_ms(k), ...
                'VariableNames', {'lacze_Mbps','zalecany','razem_p95_ms','zapas_ms'})]; %#ok<AGROW>
        end
    end
end
