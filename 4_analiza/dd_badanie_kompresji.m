function B = dd_badanie_kompresji(folder, model, cfg, katalogTmp, maxObrazow)
% Etap 2: detekcja i decyzja na obrazach po kompresji (tylko zbior testowy).
% Kazdy obraz: oryginal + JPEG(Q) + PNG + TIFF bez kompresji (odpowiednik RAW).
% B.det:     wszystkie detekcje (obraz, wariant, pewnosc, klasa, TP)
% B.pomiary: rozmiar, czasy i decyzja dla pary obraz-wariant
% B.nGT:     liczba wad (obrazy x klasy)
% Gdy cfg.KANAL.WLACZ: kazdy wariant przechodzi przez kanal z ramkowaniem
% (dd_kanal), a B.pomiary ma dodatkowo statystyki ramek i retransmisji.
% Obraz, ktorego nie da sie zdekodowac, dostaje decyzje NOK (plytka do ponownej
% kontroli - brak obrazu nie moze przepuscic wadliwej plytki).
    if nargin < 5, maxObrazow = Inf; end
    [zbior, klasy] = dd_wczytaj_coco(folder);
    zbior = zbior([zbior.czesc] == "test");
    zbior = zbior(1:min(end, maxObrazow));
    prog = progDecyzji(cfg, model);
    kanal = [];
    if isfield(cfg, 'KANAL') && cfg.KANAL.WLACZ, kanal = cfg.KANAL; end
    strumien = RandStream('mt19937ar', 'Seed', 2);   % powtarzalne bledy w kanale

    Q = sort(cfg.JAKOSCI_JPEG);
    war = ["oryginal", "JPEG_" + Q, "PNG", "RAW"];
    typ = ["", repmat("JPEG", 1, numel(Q)), "PNG_ponowny", "TIFF_brak_kompresji"];
    qq  = [NaN, Q, NaN, NaN];

    det = {};  pom = {};
    B.nGT = zeros(numel(zbior), numel(klasy));
    I = imread(fullfile(folder, zbior(1).plik));
    dd_detekcja(I, model);               % rozgrzewka, zeby nie zawyzyc 1. czasu
    for i = 1:numel(zbior)
        fprintf('[kompresja %d/%d] %s\n', i, numel(zbior), zbior(i).plik);
        I = imread(fullfile(folder, zbior(i).plik));
        kg = klasy(zbior(i).klasa);
        B.nGT(i,:) = sum(kg(:) == klasy, 1);
        for v = 1:numel(war)
            czasy = [0 0];  bajty = NaN;  Sk = [];
            if v == 1, J = I;
            else, [J, bajty, ~, czasy, Sk] = dd_kompresja(I, char(typ(v)), qq(v), katalogTmp, kanal, strumien, i);
            end
            uszkodzony = ~isempty(Sk) && (~Sk.kompletny || ~Sk.dekodowanie_ok);
            if v == 1 || typ(v) == "JPEG" || uszkodzony
                t = tic;  D = dd_detekcja(J, model, 0.02);  tDet = toc(t);
                D.TP = dd_dopasuj(D, zbior(i).bbox, kg);
                if v == 1, D0 = D; tDet0 = tDet; end
            elseif isequal(J, I)         % format bezstratny: ta sama detekcja
                D = D0;  tDet = tDet0;
            else
                error('Wariant %s nie jest bezstratny.', war(v));
            end
            dec = dd_decyzja(D, prog, cfg.MAKS_WAD);
            if ~isempty(Sk) && ~Sk.dekodowanie_ok, dec.wynik = "NOK"; end
            z = D.pewnosc >= prog;
            pom{end+1, 1} = table(i, string(zbior(i).plik), zbior(i).projekt, war(v), qq(v), ...
                bajty, czasy(1), czasy(2), tDet, dec.wynik, dec.liczbaWad, dec.klasy, ...
                sum(D.TP & z), sum(~D.TP & z), size(zbior(i).bbox, 1), 'VariableNames', ...
                {'obraz','plik','projekt','wariant','Q','bajty','t_kod_s','t_dekod_s','t_detekcja_s', ...
                'decyzja','wykryte','klasy','trafne','falszywe','wady_COCO'});
            pom{end} = [pom{end}, kolumnyKanalu(Sk, bajty)]; %#ok<AGROW>
            D.obraz = repmat(i, height(D), 1);
            D.wariant = repmat(war(v), height(D), 1);
            det{end+1, 1} = D; %#ok<AGROW>
        end
    end
    B.det = vertcat(det{:});
    B.pomiary = vertcat(pom{:});
    B.klasy = klasy;
    B.prog = prog;
end

function K = kolumnyKanalu(Sk, bajty)
% Statystyki kanalu dla jednego wiersza. Bez kanalu: na linii idzie sam plik.
    if isempty(Sk)
        K = table(bajty, 0, 0, 0, 0, 0, true, true);
    else
        K = table(Sk.bajty_linia, Sk.ramki, Sk.rundy_retransmisji, Sk.ramki_powtorzone, ...
            Sk.odrzucone_crc, Sk.utracone, Sk.kompletny, Sk.dekodowanie_ok);
    end
    K.Properties.VariableNames = {'bajty_linia','ramki','rundy_retransmisji','ramki_powtorzone', ...
        'odrzucone_crc','utracone','kompletny','dekodowanie_ok'};
end

function p = progDecyzji(cfg, model)
    p = cfg.PROG_DECYZJI;
    if isempty(p), p = model.prog; end
end
