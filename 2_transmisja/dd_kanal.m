function [bajtyOdebrane, statystyki] = dd_kanal(bajtyPliku, parametryKanalu, strumienLosowy, idObrazu)
% Kanal transmisyjny z ramkowaniem (offline, bez PLC i Factory I/O):
%
%   nadajnik  -> ramkuj: bajty pliku dzielone na ramki z CRC-32
%   kanal     -> bledy bitowe (BER) i utrata calych ramek
%   odbiornik -> sprawdzRamki: synchronizacja, dlugosc, CRC; zle ramki odrzucone
%   ARQ       -> brakujace ramki wysylane ponownie (powtarzanie wybiorcze)
%
% Format ramki (big-endian): naglowek 10 B + dane (do RAMKA_DANE) + CRC-32 4 B
%   1-2 synchronizacja 0xA5 0x5A | 3 flagi (bit 0 = ostatnia ramka) |
%   4 id obrazu (0-255) | 5-8 numer ramki (od 1) | 9-10 dlugosc danych
% Przy RAMKA_DANE = 1446 cala ramka (1460 B) miesci sie w jednym segmencie TCP.
%
% Wejscie:  bajtyPliku - bajty pliku (uint8), parametryKanalu - cfg.KANAL,
%           strumienLosowy - RandStream dla powtarzalnosci ([] = rand), idObrazu
% Wyjscie:  bajtyOdebrane - bajty po stronie odbiorczej (ta sama dlugosc;
%           brakujace ramki = zera), statystyki - ramki, bajty na linii, narzut,
%           retransmisje, odrzucone przez CRC, utracone, kompletny
    if nargin < 3, strumienLosowy = []; end
    if nargin < 4, idObrazu = 0; end

    nadane = ramkuj(bajtyPliku, idObrazu, parametryKanalu.RAMKA_DANE);
    daneOdebranychRamek = zeros(nadane.maksDaneRamki, nadane.liczbaRamek, 'uint8');
    czyOdebrana = false(1, nadane.liczbaRamek);
    statystyki = struct('ramki', nadane.liczbaRamek, 'bajty_dane', nadane.rozmiarPliku, ...
        'bajty_linia', 0, 'narzut_proc', 0, ...
        'rundy_retransmisji', 0, 'ramki_powtorzone', 0, 'odrzucone_crc', 0, ...
        'utracone', 0, 'bledy_bitowe', 0, 'nieodebrane', 0, 'kompletny', false);

    ramkiDoWyslania = 1:nadane.liczbaRamek;
    rundaRetransmisji = 0;
    while true
        % nadawanie
        naglowki = nadane.naglowki(:, ramkiDoWyslania);
        daneRamek = nadane.daneRamek(:, ramkiDoWyslania);
        sumyCrc = nadane.sumyCrc(:, ramkiDoWyslania);
        dlugosciDanych = nadane.dlugosciDanych(ramkiDoWyslania);
        statystyki.bajty_linia = statystyki.bajty_linia + sum(dlugosciDanych + 14);

        % kanal
        czyUtracona = (losuj(strumienLosowy, numel(ramkiDoWyslania)) < parametryKanalu.P_UTRATY).';
        [naglowki, daneRamek, sumyCrc, liczbaBledow] = bledyBitowe(naglowki, daneRamek, sumyCrc, ...
            dlugosciDanych, parametryKanalu.BER, strumienLosowy);
        statystyki.bledy_bitowe = statystyki.bledy_bitowe + liczbaBledow;

        % odbior
        [czyPoprawna, numeryRamek] = sprawdzRamki(naglowki, daneRamek, sumyCrc, dlugosciDanych);
        czyPoprawna = czyPoprawna & ~czyUtracona;
        statystyki.utracone = statystyki.utracone + sum(czyUtracona);
        statystyki.odrzucone_crc = statystyki.odrzucone_crc + sum(~czyPoprawna & ~czyUtracona);
        daneOdebranychRamek(:, numeryRamek(czyPoprawna)) = daneRamek(:, czyPoprawna);
        czyOdebrana(numeryRamek(czyPoprawna)) = true;

        % ARQ
        ramkiDoWyslania = find(~czyOdebrana);
        if isempty(ramkiDoWyslania) || ~parametryKanalu.ARQ || ...
                rundaRetransmisji >= parametryKanalu.MAKS_RETRANSMISJI
            break;
        end
        rundaRetransmisji = rundaRetransmisji + 1;
        statystyki.ramki_powtorzone = statystyki.ramki_powtorzone + numel(ramkiDoWyslania);
    end

    statystyki.rundy_retransmisji = rundaRetransmisji;
    statystyki.nieodebrane = sum(~czyOdebrana);
    statystyki.kompletny = all(czyOdebrana);
    statystyki.narzut_proc = 100 * (statystyki.bajty_linia / max(nadane.rozmiarPliku, 1) - 1);
    bajtyOdebrane = reshape(daneOdebranychRamek(1:nadane.rozmiarPliku), [], 1);
end

%% Nadajnik
function nadane = ramkuj(bajtyPliku, idObrazu, maksDaneRamki)
% Ramki jako kolumny: naglowki (10 x N), daneRamek (maksDaneRamki x N, ostatnia
% dopelniona zerami), sumyCrc - CRC-32 (4 x N), dlugosciDanych (1 x N).
    bajtyPliku = uint8(bajtyPliku(:));
    rozmiarPliku = numel(bajtyPliku);
    liczbaRamek = max(1, ceil(rozmiarPliku / maksDaneRamki));
    daneRamek = zeros(maksDaneRamki, liczbaRamek, 'uint8');
    daneRamek(1:rozmiarPliku) = bajtyPliku;
    dlugosciDanych = repmat(maksDaneRamki, 1, liczbaRamek);
    dlugosciDanych(liczbaRamek) = rozmiarPliku - (liczbaRamek-1)*maksDaneRamki;

    naglowki = zeros(10, liczbaRamek, 'uint8');
    naglowki(1,:) = 165;  naglowki(2,:) = 90;            % 0xA5 0x5A
    naglowki(3,liczbaRamek) = 1;                         % ostatnia ramka
    naglowki(4,:) = mod(idObrazu, 256);
    naglowki(5:8,:) = naBajty(uint32(1:liczbaRamek), 4);
    naglowki(9:10,:) = naBajty(uint32(dlugosciDanych), 2);

    nadane = struct('naglowki', naglowki, 'daneRamek', daneRamek, ...
        'sumyCrc', crcRamek(naglowki, daneRamek, dlugosciDanych), ...
        'dlugosciDanych', dlugosciDanych, 'liczbaRamek', liczbaRamek, ...
        'maksDaneRamki', maksDaneRamki, 'rozmiarPliku', rozmiarPliku);
end

%% Kanal
function [naglowki, daneRamek, sumyCrc, liczbaBledow] = bledyBitowe(naglowki, daneRamek, sumyCrc, ...
        dlugosciDanych, BER, strumienLosowy)
% Odwraca bity na linii niezaleznie z prawdopodobienstwem BER. Pozycje bledow
% losowane jako odstepy geometryczne, wiec nie trzeba losowac kazdego bitu.
    liczbaBledow = 0;
    if BER <= 0, return; end
    bajtyRamkiNaLinii = 14 + dlugosciDanych;
    liczbaBitow = 8 * sum(bajtyRamkiNaLinii);
    pozycjeBledow = [];  ostatniaPozycja = 0;
    while ostatniaPozycja < liczbaBitow
        liczbaLosowan = ceil(liczbaBitow*BER + 5*sqrt(liczbaBitow*BER) + 10);
        nowePozycje = ostatniaPozycja + cumsum(floor(log(losuj(strumienLosowy, liczbaLosowan)) / log1p(-BER)) + 1);
        pozycjeBledow = [pozycjeBledow; nowePozycje(nowePozycje <= liczbaBitow)]; %#ok<AGROW>
        ostatniaPozycja = nowePozycje(end);
    end
    liczbaBledow = numel(pozycjeBledow);
    koniecRamki = cumsum(bajtyRamkiNaLinii);
    nrRamki = 1;
    for nrBledu = 1:liczbaBledow           % pozycje rosna: jedno przejscie po ramkach
        nrBajtuNaLinii = floor((pozycjeBledow(nrBledu) - 1) / 8) + 1;
        maskaBitu = uint8(2^mod(pozycjeBledow(nrBledu) - 1, 8));
        while nrBajtuNaLinii > koniecRamki(nrRamki), nrRamki = nrRamki + 1; end
        bajtWRamce = nrBajtuNaLinii - (koniecRamki(nrRamki) - bajtyRamkiNaLinii(nrRamki));
        dlugosc = dlugosciDanych(nrRamki);
        if bajtWRamce <= 10
            naglowki(bajtWRamce,nrRamki) = bitxor(naglowki(bajtWRamce,nrRamki), maskaBitu);
        elseif bajtWRamce <= 10 + dlugosc
            daneRamek(bajtWRamce-10,nrRamki) = bitxor(daneRamek(bajtWRamce-10,nrRamki), maskaBitu);
        else
            sumyCrc(bajtWRamce-10-dlugosc,nrRamki) = bitxor(sumyCrc(bajtWRamce-10-dlugosc,nrRamki), maskaBitu);
        end
    end
end

%% Odbiornik
function [czyPoprawna, numeryRamek] = sprawdzRamki(naglowki, daneRamek, sumyCrc, dlugosciNaLinii)
% Ramka jest dobra, gdy zgadza sie synchronizacja, dlugosc i CRC-32.
% Blad w polu dlugosci przesuwa miejsce, z ktorego odbiornik czyta CRC,
% wiec taka ramka zawsze odpada - tu zapisane wprost przez dlugosciNaLinii.
    numeryRamek = double(naglowki(5,:))*2^24 + double(naglowki(6,:))*2^16 + ...
        double(naglowki(7,:))*2^8 + double(naglowki(8,:));
    dlugosciZNaglowka = double(naglowki(9,:))*256 + double(naglowki(10,:));
    czyPoprawna = naglowki(1,:) == 165 & naglowki(2,:) == 90 & dlugosciZNaglowka == dlugosciNaLinii;
    if any(czyPoprawna)
        czyPoprawna(czyPoprawna) = all(crcRamek(naglowki(:,czyPoprawna), daneRamek(:,czyPoprawna), ...
            dlugosciZNaglowka(czyPoprawna)) == sumyCrc(:,czyPoprawna), 1);
    end
end

%% CRC-32
function sumyCrc = crcRamek(naglowki, daneRamek, dlugosciDanych)
% CRC-32 naglowka i danych kazdej ramki jako 4 bajty (4 x N).
% Pelne ramki liczone razem (wektorowo), krotsze osobno (zwykle tylko ostatnia).
    crcLiczbowo = zeros(1, size(naglowki, 2), 'uint32');
    czyPelna = dlugosciDanych == size(daneRamek, 1);
    if any(czyPelna)
        crcLiczbowo(czyPelna) = crc32([naglowki(:,czyPelna); daneRamek(:,czyPelna)]);
    end
    for nrRamki = find(~czyPelna)
        crcLiczbowo(nrRamki) = crc32([naglowki(:,nrRamki); daneRamek(1:dlugosciDanych(nrRamki), nrRamki)]);
    end
    sumyCrc = naBajty(crcLiczbowo, 4);
end

function crc = crc32(kolumnyBajtow)
% CRC-32 (IEEE 802.3, jak w Ethernet, ZIP i PNG) kazdej kolumny (uint8).
% Wzorzec: crc32('123456789') = 0xCBF43926.
    persistent tablicaCrc
    if isempty(tablicaCrc)
        tablicaCrc = zeros(1, 256, 'uint32');
        for bajt = 0:255
            reszta = uint32(bajt);
            for nrBitu = 1:8
                if bitand(reszta, 1), reszta = bitxor(bitshift(reszta, -1), uint32(hex2dec('EDB88320')));
                else, reszta = bitshift(reszta, -1);
                end
            end
            tablicaCrc(bajt+1) = reszta;
        end
    end
    crc = repmat(uint32(hex2dec('FFFFFFFF')), 1, size(kolumnyBajtow, 2));
    for nrWiersza = 1:size(kolumnyBajtow, 1)
        indeks = double(bitand(bitxor(crc, uint32(kolumnyBajtow(nrWiersza,:))), uint32(255))) + 1;
        crc = bitxor(bitshift(crc, -8), tablicaCrc(indeks));
    end
    crc = bitxor(crc, uint32(hex2dec('FFFFFFFF')));
end

%% Pomocnicze
function bajty = naBajty(liczby, liczbaBajtow)
% liczby uint32 (wiersz) -> liczbaBajtow bajtow big-endian (liczbaBajtow x numel(liczby))
    bajty = zeros(liczbaBajtow, numel(liczby), 'uint8');
    for nrBajtu = 1:liczbaBajtow
        bajty(nrBajtu,:) = uint8(bitand(bitshift(liczby, -8*(liczbaBajtow-nrBajtu)), uint32(255)));
    end
end

function liczbyLosowe = losuj(strumienLosowy, ile)
    if isempty(strumienLosowy), liczbyLosowe = rand(ile, 1);
    else, liczbyLosowe = rand(strumienLosowy, ile, 1);
    end
end
