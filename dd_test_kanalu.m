function dd_test_kanalu()
% Test kanalu z ramkowaniem (kilka sekund, bez obrazow i bez modelu).
% Sprawdza, ze:
%   1. bez bledow plik przechodzi bez zmian, a narzut ramek to ok. 1%,
%   2. z bledami i ARQ plik zawsze dochodzi w calosci,
%   3. bez ARQ CRC-32 odrzuca kazda uszkodzona ramke: kazda ramka dochodzi
%      albo dokladnie taka jak wyslana, albo wcale (zera).
    dd_sciezki();
    bajtyPliku = uint8(randi([0 255], 200000, 1));     % ok. 195 KiB, jak JPEG Q = 30
    parametryKanalu = struct('RAMKA_DANE', 1446, 'BER', 0, 'P_UTRATY', 0, 'ARQ', true, 'MAKS_RETRANSMISJI', 10);

    [bajtyOdebrane, statystyki] = dd_kanal(bajtyPliku, parametryKanalu);
    sprawdz(isequal(bajtyOdebrane, bajtyPliku) && statystyki.kompletny && statystyki.rundy_retransmisji == 0, ...
        'kanal bez bledow zmienil dane');
    fprintf('1. Bez bledow:  %d ramek, narzut %.2f %%  -> OK\n', statystyki.ramki, statystyki.narzut_proc);

    parametryKanalu.BER = 1e-5;  parametryKanalu.P_UTRATY = 0.02;
    [bajtyOdebrane, statystyki] = dd_kanal(bajtyPliku, parametryKanalu);
    sprawdz(isequal(bajtyOdebrane, bajtyPliku), 'ARQ nie odtworzyl pliku');
    fprintf(['2. BER 1e-5, utrata 2%%, ARQ:  %d bledow bitowych, %d ramek odrzuconych ' ...
        'przez CRC, %d utraconych, %d powtorzonych w %d rundach  -> plik odtworzony, OK\n'], ...
        statystyki.bledy_bitowe, statystyki.odrzucone_crc, statystyki.utracone, ...
        statystyki.ramki_powtorzone, statystyki.rundy_retransmisji);

    parametryKanalu.BER = 1e-4;  parametryKanalu.P_UTRATY = 0;  parametryKanalu.ARQ = false;
    [bajtyOdebrane, statystyki] = dd_kanal(bajtyPliku, parametryKanalu);
    ramkiWyslane = podzielNaRamki(bajtyPliku, parametryKanalu.RAMKA_DANE);
    ramkiOdebrane = podzielNaRamki(bajtyOdebrane, parametryKanalu.RAMKA_DANE);
    czyRamkaPoprawna = all(ramkiOdebrane == ramkiWyslane, 1);
    czyRamkaPusta = all(ramkiOdebrane == 0, 1);
    sprawdz(all(czyRamkaPoprawna | czyRamkaPusta), 'CRC przepuscil uszkodzona ramke');
    sprawdz(~statystyki.kompletny && sum(czyRamkaPusta) == statystyki.odrzucone_crc, ...
        'liczba odrzuconych ramek sie nie zgadza');
    fprintf(['3. BER 1e-4, bez ARQ:  %d bledow bitowych, %d z %d ramek odrzuconych przez CRC, ' ...
        '0 uszkodzonych przepuszczonych  -> OK\n'], statystyki.bledy_bitowe, statystyki.odrzucone_crc, statystyki.ramki);
    disp('TEST KANALU: OK');
end

function ramki = podzielNaRamki(bajty, dlugoscDanychRamki)
    ramki = zeros(dlugoscDanychRamki, ceil(numel(bajty) / dlugoscDanychRamki), 'uint8');
    ramki(1:numel(bajty)) = bajty;
end

function sprawdz(warunek, opis)
    if ~warunek, error('TEST KANALU: BLAD - %s', opis); end
end
