function [odebrane, S] = dd_kanal(dane, k, strumien, idObrazu)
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
% Wejscie:  dane - bajty pliku (uint8), k - cfg.KANAL,
%           strumien - RandStream dla powtarzalnosci ([] = rand), idObrazu
% Wyjscie:  odebrane - bajty po stronie odbiorczej (ta sama dlugosc; brakujace
%           ramki = zera), S - statystyki: ramki, bajty na linii, narzut,
%           retransmisje, odrzucone przez CRC, utracone, kompletny
    if nargin < 3, strumien = []; end
    if nargin < 4, idObrazu = 0; end

    R = ramkuj(dane, idObrazu, k.RAMKA_DANE);
    odebranaRamka = zeros(R.L, R.N, 'uint8');
    jest = false(1, R.N);
    S = struct('ramki', R.N, 'bajty_dane', R.rozmiar, 'bajty_linia', 0, 'narzut_proc', 0, ...
        'rundy_retransmisji', 0, 'ramki_powtorzone', 0, 'odrzucone_crc', 0, ...
        'utracone', 0, 'bledy_bitowe', 0, 'nieodebrane', 0, 'kompletny', false);

    doWyslania = 1:R.N;
    runda = 0;
    while true
        % nadawanie
        H = R.H(:,doWyslania);  P = R.P(:,doWyslania);  C = R.C(:,doWyslania);
        dl = R.dl(doWyslania);
        S.bajty_linia = S.bajty_linia + sum(dl + 14);

        % kanal
        utracona = (losuj(strumien, numel(doWyslania)) < k.P_UTRATY).';
        [H, P, C, ileBledow] = bledyBitowe(H, P, C, dl, k.BER, strumien);
        S.bledy_bitowe = S.bledy_bitowe + ileBledow;

        % odbior
        [ok, nr] = sprawdzRamki(H, P, C, dl);
        ok = ok & ~utracona;
        S.utracone = S.utracone + sum(utracona);
        S.odrzucone_crc = S.odrzucone_crc + sum(~ok & ~utracona);
        odebranaRamka(:, nr(ok)) = P(:, ok);
        jest(nr(ok)) = true;

        % ARQ
        doWyslania = find(~jest);
        if isempty(doWyslania) || ~k.ARQ || runda >= k.MAKS_RETRANSMISJI, break; end
        runda = runda + 1;
        S.ramki_powtorzone = S.ramki_powtorzone + numel(doWyslania);
    end

    S.rundy_retransmisji = runda;
    S.nieodebrane = sum(~jest);
    S.kompletny = all(jest);
    S.narzut_proc = 100 * (S.bajty_linia / max(R.rozmiar, 1) - 1);
    odebrane = reshape(odebranaRamka(1:R.rozmiar), [], 1);
end

%% Nadajnik
function R = ramkuj(dane, idObrazu, L)
% Ramki jako kolumny: H naglowki (10 x N), P dane (L x N, ostatnia dopelniona
% zerami), C sumy CRC-32 (4 x N), dl dlugosci danych.
    dane = uint8(dane(:));
    n = numel(dane);
    N = max(1, ceil(n / L));
    P = zeros(L, N, 'uint8');
    P(1:n) = dane;
    dl = repmat(L, 1, N);
    dl(N) = n - (N-1)*L;

    H = zeros(10, N, 'uint8');
    H(1,:) = 165;  H(2,:) = 90;            % 0xA5 0x5A
    H(3,N) = 1;                            % ostatnia ramka
    H(4,:) = mod(idObrazu, 256);
    H(5:8,:) = naBajty(uint32(1:N), 4);
    H(9:10,:) = naBajty(uint32(dl), 2);

    R = struct('H', H, 'P', P, 'C', crcRamek(H, P, dl), 'dl', dl, 'N', N, 'L', L, 'rozmiar', n);
end

%% Kanal
function [H, P, C, ile] = bledyBitowe(H, P, C, dl, BER, strumien)
% Odwraca bity na linii niezaleznie z prawdopodobienstwem BER. Pozycje bledow
% losowane jako odstepy geometryczne, wiec nie trzeba losowac kazdego bitu.
    ile = 0;
    if BER <= 0, return; end
    w = 14 + dl;                           % bajty kazdej ramki na linii
    bity = 8 * sum(w);
    poz = [];  ost = 0;
    while ost < bity
        m = ceil(bity*BER + 5*sqrt(bity*BER) + 10);
        p = ost + cumsum(floor(log(losuj(strumien, m)) / log1p(-BER)) + 1);
        poz = [poz; p(p <= bity)]; %#ok<AGROW>
        ost = p(end);
    end
    ile = numel(poz);
    koniec = cumsum(w);
    r = 1;
    for e = 1:ile                          % pozycje rosna: jedno przejscie po ramkach
        bajt = floor((poz(e) - 1) / 8) + 1;
        maska = uint8(2^mod(poz(e) - 1, 8));
        while bajt > koniec(r), r = r + 1; end
        b = bajt - (koniec(r) - w(r));     % bajt w ramce (kolejnosc na linii)
        if b <= 10
            H(b,r) = bitxor(H(b,r), maska);
        elseif b <= 10 + dl(r)
            P(b-10,r) = bitxor(P(b-10,r), maska);
        else
            C(b-10-dl(r),r) = bitxor(C(b-10-dl(r),r), maska);
        end
    end
end

%% Odbiornik
function [ok, nr] = sprawdzRamki(H, P, C, dlNaLinii)
% Ramka jest dobra, gdy zgadza sie synchronizacja, dlugosc i CRC-32.
% Blad w polu dlugosci przesuwa miejsce, z ktorego odbiornik czyta CRC,
% wiec taka ramka zawsze odpada - tu zapisane wprost przez dlNaLinii.
    nr = double(H(5,:))*2^24 + double(H(6,:))*2^16 + double(H(7,:))*2^8 + double(H(8,:));
    dl = double(H(9,:))*256 + double(H(10,:));
    ok = H(1,:) == 165 & H(2,:) == 90 & dl == dlNaLinii;
    if any(ok)
        ok(ok) = all(crcRamek(H(:,ok), P(:,ok), dl(ok)) == C(:,ok), 1);
    end
end

%% CRC-32
function C = crcRamek(H, P, dl)
% CRC-32 naglowka i danych kazdej ramki jako 4 bajty (4 x N).
% Pelne ramki liczone razem (wektorowo), krotsze osobno (zwykle tylko ostatnia).
    c = zeros(1, size(H, 2), 'uint32');
    pelne = dl == size(P, 1);
    if any(pelne), c(pelne) = crc32([H(:,pelne); P(:,pelne)]); end
    for j = find(~pelne)
        c(j) = crc32([H(:,j); P(1:dl(j), j)]);
    end
    C = naBajty(c, 4);
end

function c = crc32(M)
% CRC-32 (IEEE 802.3, jak w Ethernet, ZIP i PNG) kazdej kolumny M (uint8).
% Wzorzec: crc32('123456789') = 0xCBF43926.
    persistent T
    if isempty(T)
        T = zeros(1, 256, 'uint32');
        for n = 0:255
            r = uint32(n);
            for b = 1:8
                if bitand(r, 1), r = bitxor(bitshift(r, -1), uint32(hex2dec('EDB88320')));
                else, r = bitshift(r, -1);
                end
            end
            T(n+1) = r;
        end
    end
    c = repmat(uint32(hex2dec('FFFFFFFF')), 1, size(M, 2));
    for i = 1:size(M, 1)
        c = bitxor(bitshift(c, -8), T(double(bitand(bitxor(c, uint32(M(i,:))), uint32(255))) + 1));
    end
    c = bitxor(c, uint32(hex2dec('FFFFFFFF')));
end

%% Pomocnicze
function B = naBajty(x, k)
% liczby uint32 (wiersz) -> k bajtow big-endian (k x numel(x))
    B = zeros(k, numel(x), 'uint8');
    for j = 1:k
        B(j,:) = uint8(bitand(bitshift(x, -8*(k-j)), uint32(255)));
    end
end

function x = losuj(strumien, n)
    if isempty(strumien), x = rand(n, 1);
    else, x = rand(strumien, n, 1);
    end
end
