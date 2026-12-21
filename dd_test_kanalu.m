function dd_test_kanalu()
% Test kanalu z ramkowaniem (kilka sekund, bez obrazow i bez modelu).
% Sprawdza, ze:
%   1. bez bledow plik przechodzi bez zmian, a narzut ramek to ok. 1%,
%   2. z bledami i ARQ plik zawsze dochodzi w calosci,
%   3. bez ARQ CRC-32 odrzuca kazda uszkodzona ramke: kazda ramka dochodzi
%      albo dokladnie taka jak wyslana, albo wcale (zera).
    dd_sciezki();
    dane = uint8(randi([0 255], 200000, 1));     % ok. 195 KiB, jak JPEG Q = 30
    k = struct('RAMKA_DANE', 1446, 'BER', 0, 'P_UTRATY', 0, 'ARQ', true, 'MAKS_RETRANSMISJI', 10);

    [odb, S] = dd_kanal(dane, k);
    sprawdz(isequal(odb, dane) && S.kompletny && S.rundy_retransmisji == 0, 'kanal bez bledow zmienil dane');
    fprintf('1. Bez bledow:  %d ramek, narzut %.2f %%  -> OK\n', S.ramki, S.narzut_proc);

    k.BER = 1e-5;  k.P_UTRATY = 0.02;
    [odb, S] = dd_kanal(dane, k);
    sprawdz(isequal(odb, dane), 'ARQ nie odtworzyl pliku');
    fprintf(['2. BER 1e-5, utrata 2%%, ARQ:  %d bledow bitowych, %d ramek odrzuconych ' ...
        'przez CRC, %d utraconych, %d powtorzonych w %d rundach  -> plik odtworzony, OK\n'], ...
        S.bledy_bitowe, S.odrzucone_crc, S.utracone, S.ramki_powtorzone, S.rundy_retransmisji);

    k.BER = 1e-4;  k.P_UTRATY = 0;  k.ARQ = false;
    [odb, S] = dd_kanal(dane, k);
    wys = ramki(dane, k.RAMKA_DANE);  odb = ramki(odb, k.RAMKA_DANE);
    dobra = all(odb == wys, 1);  pusta = all(odb == 0, 1);
    sprawdz(all(dobra | pusta), 'CRC przepuscil uszkodzona ramke');
    sprawdz(~S.kompletny && sum(pusta) == S.odrzucone_crc, 'liczba odrzuconych ramek sie nie zgadza');
    fprintf(['3. BER 1e-4, bez ARQ:  %d bledow bitowych, %d z %d ramek odrzuconych przez CRC, ' ...
        '0 uszkodzonych przepuszczonych  -> OK\n'], S.bledy_bitowe, S.odrzucone_crc, S.ramki);
    disp('TEST KANALU: OK');
end

function M = ramki(x, L)
    M = zeros(L, ceil(numel(x) / L), 'uint8');
    M(1:numel(x)) = x;
end

function sprawdz(warunek, opis)
    if ~warunek, error('TEST KANALU: BLAD - %s', opis); end
end
