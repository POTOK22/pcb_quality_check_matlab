function [opoznienia, zalecenia] = dd_transmisja(badanie, cfg, minimalnaJakosc)
% Model opoznienia inspekcji jednej plytki:
%   T = kodowanie + przesyl + opoznienie sieci + dekodowanie + detekcja
%   przesyl = 8 * bajty na linii / (przeplywnosc lacza * sprawnosc protokolu)
%   opoznienie sieci = (1 + 2 * rundy retransmisji) * OPOZNIENIE_SIECI_S
% Bajty na linii z dd_kanal: plik + naglowki i CRC ramek + ramki powtorzone
% (bez kanalu: sam plik). Kazda runda ARQ to zgloszenie braku i ponowne
% wyslanie, czyli dodatkowo dwa razy opoznienie sieci.
% Czasy kodowania, dekodowania i detekcji sa ZMIERZONE na tym komputerze,
% a przesyl jest LICZONY. RAW: dane bez kodowania (czasy kodeka = 0).
% opoznienia: tabela wariant x lacze. zalecenia: zalecany wariant dla kazdego lacza.
    pomiary = badanie.pomiary(badanie.pomiary.wariant ~= "oryginal", :);
    czyRaw = pomiary.wariant == "RAW";
    pomiary.t_kod_s(czyRaw) = 0;  pomiary.t_dekod_s(czyRaw) = 0;
    % Czas detekcji nie zalezy od Q (ten sam rozmiar obrazu), wiec dla kazdego
    % obrazu bierzemy mediane z wariantow - inaczej szum pomiaru wybieralby wariant.
    for nrObrazu = unique(pomiary.obraz).'
        tenObraz = pomiary.obraz == nrObrazu;
        pomiary.t_detekcja_s(tenObraz) = median(pomiary.t_detekcja_s(tenObraz));
    end
    warianty = unique(pomiary.wariant, 'stable');
    opoznienia = table();
    for przeplywnoscMbps = cfg.LACZE_MBPS
        for wariant = warianty.'
            pomiaryWariantu = pomiary(pomiary.wariant == wariant, :);
            czasPrzesylu = 8 * pomiaryWariantu.bajty_linia / (przeplywnoscMbps * 1e6 * cfg.SPRAWNOSC_PROTOKOLU);
            czasSieci = cfg.OPOZNIENIE_SIECI_S * (1 + 2 * pomiaryWariantu.rundy_retransmisji);
            czasCalkowity = pomiaryWariantu.t_kod_s + czasPrzesylu + czasSieci + ...
                pomiaryWariantu.t_dekod_s + pomiaryWariantu.t_detekcja_s;
            czas95Percentyl = prctile(czasCalkowity, 95);
            detekcjaUtrzymana = ((wariant == "RAW" || wariant == "PNG") && all(pomiaryWariantu.kompletny)) ...
                || pomiaryWariantu.Q(1) >= minimalnaJakosc;
            opoznienia = [opoznienia; table(przeplywnoscMbps, wariant, pomiaryWariantu.Q(1), ...
                mean(pomiaryWariantu.bajty)/1024, ...
                100*mean(pomiaryWariantu.bajty_linia ./ pomiaryWariantu.bajty - 1), ...
                mean(pomiaryWariantu.ramki_powtorzone), sum(~pomiaryWariantu.kompletny), ...
                1e3*median(pomiaryWariantu.t_kod_s), 1e3*median(czasPrzesylu), ...
                1e3*median(pomiaryWariantu.t_dekod_s), 1e3*median(pomiaryWariantu.t_detekcja_s), ...
                1e3*median(czasCalkowity), 1e3*czas95Percentyl, czas95Percentyl <= cfg.CZAS_CYKLU_S, ...
                detekcjaUtrzymana, 'VariableNames', ...
                {'lacze_Mbps','wariant','Q','rozmiar_KiB','narzut_linii_proc','ramki_powtorzone', ...
                'obrazy_niekompletne','kodowanie_ms','przesyl_ms', ...
                'dekodowanie_ms','detekcja_ms','razem_mediana_ms','razem_p95_ms', ...
                'miesci_sie_w_cyklu','detekcja_utrzymana'})]; %#ok<AGROW>
        end
    end
    zalecenia = table();
    for przeplywnoscMbps = cfg.LACZE_MBPS
        kandydaci = opoznienia(opoznienia.lacze_Mbps == przeplywnoscMbps & ...
            opoznienia.detekcja_utrzymana & opoznienia.miesci_sie_w_cyklu, :);
        if isempty(kandydaci)
            zalecenia = [zalecenia; table(przeplywnoscMbps, "brak", NaN, NaN, ...
                'VariableNames', {'lacze_Mbps','zalecany','razem_p95_ms','zapas_ms'})]; %#ok<AGROW>
        else
            [~, najlepszy] = min(kandydaci.razem_mediana_ms);
            zalecenia = [zalecenia; table(przeplywnoscMbps, kandydaci.wariant(najlepszy), ...
                kandydaci.razem_p95_ms(najlepszy), 1e3*cfg.CZAS_CYKLU_S - kandydaci.razem_p95_ms(najlepszy), ...
                'VariableNames', {'lacze_Mbps','zalecany','razem_p95_ms','zapas_ms'})]; %#ok<AGROW>
        end
    end
end
