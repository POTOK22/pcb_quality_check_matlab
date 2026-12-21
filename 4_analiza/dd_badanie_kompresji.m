function badanie = dd_badanie_kompresji(folderObrazow, model, cfg, katalogTymczasowy, maksObrazow)
% Etap 2: detekcja i decyzja na obrazach po kompresji (tylko zbior testowy).
% Kazdy obraz: oryginal + JPEG(Q) + PNG + TIFF bez kompresji (odpowiednik RAW).
% badanie.detekcje:      wszystkie detekcje (obraz, wariant, pewnosc, klasa, TP)
% badanie.pomiary:       rozmiar, czasy i decyzja dla pary obraz-wariant
% badanie.liczbaWadCoco: liczba wad wzorcowych (obrazy x klasy)
% Gdy cfg.KANAL.WLACZ: kazdy wariant przechodzi przez kanal z ramkowaniem
% (dd_kanal), a badanie.pomiary ma dodatkowo statystyki ramek i retransmisji.
% Obraz, ktorego nie da sie zdekodowac, dostaje decyzje NOK (plytka do ponownej
% kontroli - brak obrazu nie moze przepuscic wadliwej plytki).
    if nargin < 5, maksObrazow = Inf; end
    [zbior, klasy] = dd_wczytaj_coco(folderObrazow);
    zbior = zbior([zbior.czesc] == "test");
    zbior = zbior(1:min(end, maksObrazow));
    progDecyzji = wybierzProgDecyzji(cfg, model);
    parametryKanalu = [];
    if isfield(cfg, 'KANAL') && cfg.KANAL.WLACZ, parametryKanalu = cfg.KANAL; end
    strumienLosowy = RandStream('mt19937ar', 'Seed', 2);   % powtarzalne bledy w kanale

    jakosci = sort(cfg.JAKOSCI_JPEG);
    nazwyWariantow = ["oryginal", "JPEG_" + jakosci, "PNG", "RAW"];
    formatyPlikow  = ["", repmat("JPEG", 1, numel(jakosci)), "PNG_ponowny", "TIFF_brak_kompresji"];
    jakosciJpeg    = [NaN, jakosci, NaN, NaN];      % NaN = wariant bez parametru Quality

    listaDetekcji = {};  listaPomiarow = {};
    badanie.liczbaWadCoco = zeros(numel(zbior), numel(klasy));
    obraz = imread(fullfile(folderObrazow, zbior(1).plik));
    dd_detekcja(obraz, model);               % rozgrzewka, zeby nie zawyzyc 1. czasu
    for nrObrazu = 1:numel(zbior)
        fprintf('[kompresja %d/%d] %s\n', nrObrazu, numel(zbior), zbior(nrObrazu).plik);
        obraz = imread(fullfile(folderObrazow, zbior(nrObrazu).plik));
        klasyWzorca = klasy(zbior(nrObrazu).klasa);
        badanie.liczbaWadCoco(nrObrazu,:) = sum(klasyWzorca(:) == klasy, 1);
        for nrWariantu = 1:numel(nazwyWariantow)
            czasy = [0 0];  rozmiarPlikuB = NaN;  statystykiKanalu = [];
            if nrWariantu == 1
                obrazOdebrany = obraz;
            else
                [obrazOdebrany, rozmiarPlikuB, ~, czasy, statystykiKanalu] = dd_kompresja(obraz, ...
                    char(formatyPlikow(nrWariantu)), jakosciJpeg(nrWariantu), katalogTymczasowy, ...
                    parametryKanalu, strumienLosowy, nrObrazu);
            end
            uszkodzony = ~isempty(statystykiKanalu) && ...
                (~statystykiKanalu.kompletny || ~statystykiKanalu.dekodowanie_ok);
            if nrWariantu == 1 || formatyPlikow(nrWariantu) == "JPEG" || uszkodzony
                stoper = tic;  detekcje = dd_detekcja(obrazOdebrany, model, 0.02);  czasDetekcji = toc(stoper);
                detekcje.TP = dd_dopasuj(detekcje, zbior(nrObrazu).bbox, klasyWzorca);
                if nrWariantu == 1, detekcjeOryginalu = detekcje; czasDetekcjiOryginalu = czasDetekcji; end
            elseif isequal(obrazOdebrany, obraz)     % format bezstratny: ta sama detekcja
                detekcje = detekcjeOryginalu;  czasDetekcji = czasDetekcjiOryginalu;
            else
                error('Wariant %s nie jest bezstratny.', nazwyWariantow(nrWariantu));
            end
            decyzja = dd_decyzja(detekcje, progDecyzji, cfg.MAKS_WAD);
            if ~isempty(statystykiKanalu) && ~statystykiKanalu.dekodowanie_ok, decyzja.wynik = "NOK"; end
            powyzejProgu = detekcje.pewnosc >= progDecyzji;
            listaPomiarow{end+1, 1} = table(nrObrazu, string(zbior(nrObrazu).plik), zbior(nrObrazu).projekt, ...
                nazwyWariantow(nrWariantu), jakosciJpeg(nrWariantu), ...
                rozmiarPlikuB, czasy(1), czasy(2), czasDetekcji, decyzja.wynik, decyzja.liczbaWad, decyzja.klasy, ...
                sum(detekcje.TP & powyzejProgu), sum(~detekcje.TP & powyzejProgu), size(zbior(nrObrazu).bbox, 1), ...
                'VariableNames', ...
                {'obraz','plik','projekt','wariant','Q','bajty','t_kod_s','t_dekod_s','t_detekcja_s', ...
                'decyzja','wykryte','klasy','trafne','falszywe','wady_COCO'}); %#ok<AGROW>
            listaPomiarow{end} = [listaPomiarow{end}, kolumnyKanalu(statystykiKanalu, rozmiarPlikuB)];
            detekcje.obraz = repmat(nrObrazu, height(detekcje), 1);
            detekcje.wariant = repmat(nazwyWariantow(nrWariantu), height(detekcje), 1);
            listaDetekcji{end+1, 1} = detekcje; %#ok<AGROW>
        end
    end
    badanie.detekcje = vertcat(listaDetekcji{:});
    badanie.pomiary = vertcat(listaPomiarow{:});
    badanie.klasy = klasy;
    badanie.progDecyzji = progDecyzji;
end

function kolumny = kolumnyKanalu(statystykiKanalu, rozmiarPlikuB)
% Statystyki kanalu dla jednego wiersza. Bez kanalu: na linii idzie sam plik.
    if isempty(statystykiKanalu)
        kolumny = table(rozmiarPlikuB, 0, 0, 0, 0, 0, true, true);
    else
        kolumny = table(statystykiKanalu.bajty_linia, statystykiKanalu.ramki, ...
            statystykiKanalu.rundy_retransmisji, statystykiKanalu.ramki_powtorzone, ...
            statystykiKanalu.odrzucone_crc, statystykiKanalu.utracone, ...
            statystykiKanalu.kompletny, statystykiKanalu.dekodowanie_ok);
    end
    kolumny.Properties.VariableNames = {'bajty_linia','ramki','rundy_retransmisji','ramki_powtorzone', ...
        'odrzucone_crc','utracone','kompletny','dekodowanie_ok'};
end

function prog = wybierzProgDecyzji(cfg, model)
% cfg.PROG_DECYZJI, a gdy pusty - prog dobrany na walidacji i zapisany w modelu
    prog = cfg.PROG_DECYZJI;
    if isempty(prog), prog = model.prog; end
end
