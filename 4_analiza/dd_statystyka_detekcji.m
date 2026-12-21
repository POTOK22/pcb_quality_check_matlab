function [miary, minimalnaJakosc] = dd_statystyka_detekcji(badanie, cfg)
% Miary detekcji w funkcji jakosci JPEG z 95% przedzialami ufnosci (bootstrap).
% Losowane sa cale obrazy, te same dla kazdego Q, wiec roznice wzgledem
% oryginalu sa parowane. minimalnaJakosc: najmniejsze Q, dla ktorego (i dla
% wszystkich wyzszych) dolna granica przedzialu spadku mAP50 i recall
% >= -MARGINES_SPADKU.
    jakosci = sort(cfg.JAKOSCI_JPEG);
    nazwyWariantow = ["oryginal", "JPEG_" + jakosci];
    liczbaWariantow = numel(nazwyWariantow);
    liczbaObrazow = size(badanie.liczbaWadCoco, 1);
    liczbaLosowan = cfg.BOOTSTRAP;
    strumienLosowy = RandStream('mt19937ar', 'Seed', 1);
    wagiObrazow = zeros(liczbaObrazow, liczbaLosowan);   % ile razy obraz trafil do losowania
    for nrLosowania = 1:liczbaLosowan
        wagiObrazow(:,nrLosowania) = accumarray(randi(strumienLosowy, liczbaObrazow, liczbaObrazow, 1), ...
            1, [liczbaObrazow 1]);
    end

    nazwyMiar = ["mAP50", "recall", "precision"];
    miaryZbioru = zeros(liczbaWariantow, 3);
    miaryBootstrap = zeros(liczbaWariantow, 3, liczbaLosowan);
    apKlas = zeros(liczbaWariantow, numel(badanie.klasy));
    for nrWariantu = 1:liczbaWariantow
        detekcje = badanie.detekcje(badanie.detekcje.wariant == nazwyWariantow(nrWariantu), ...
            {'pewnosc','klasa','TP','obraz'});
        wynik = miaryDetekcji(detekcje, badanie.liczbaWadCoco, badanie.klasy, badanie.progDecyzji);
        miaryZbioru(nrWariantu,:) = [wynik.mAP50, wynik.recall, wynik.precision];
        apKlas(nrWariantu,:) = wynik.AP50;
        for nrLosowania = 1:liczbaLosowan
            wynik = miaryDetekcji(detekcje, badanie.liczbaWadCoco, badanie.klasy, badanie.progDecyzji, ...
                wagiObrazow(:,nrLosowania));
            miaryBootstrap(nrWariantu,:,nrLosowania) = [wynik.mAP50, wynik.recall, wynik.precision];
        end
    end

    miary = table(nazwyWariantow.', [NaN, jakosci].', 'VariableNames', {'wariant', 'Q'});
    for nrMiary = 1:3
        przedzial = prctile(squeeze(miaryBootstrap(:,nrMiary,:)), [2.5 97.5], 2);
        miary.(nazwyMiar(nrMiary)) = miaryZbioru(:,nrMiary);
        miary.(nazwyMiar(nrMiary) + "_dol") = przedzial(:,1);
        miary.(nazwyMiar(nrMiary) + "_gora") = przedzial(:,2);
    end
    for nrMiary = 1:2
        roznice = squeeze(miaryBootstrap(:,nrMiary,:) - miaryBootstrap(1,nrMiary,:));
        przedzial = prctile(roznice, [2.5 97.5], 2);
        miary.("d_" + nazwyMiar(nrMiary)) = miaryZbioru(:,nrMiary) - miaryZbioru(1,nrMiary);
        miary.("d_" + nazwyMiar(nrMiary) + "_dol") = przedzial(:,1);
        miary.("d_" + nazwyMiar(nrMiary) + "_gora") = przedzial(:,2);
    end
    for nrKlasy = 1:numel(badanie.klasy)
        miary.("AP50_" + badanie.klasy(nrKlasy)) = apKlas(:,nrKlasy);
    end
    pomiary = badanie.pomiary;
    miary.plytki_NOK_proc = arrayfun(@(wariant) ...
        100*mean(pomiary.decyzja(pomiary.wariant == wariant) == "NOK"), miary.wariant);
    % Brak plytek bez wad: przyblizenie falszywego alarmu = plytki, na ktorych
    % siec wskazala wade w miejscu (lub klasie) niezgodnym z COCO.
    miary.plytki_z_falszywa_proc = arrayfun(@(wariant) ...
        100*mean(pomiary.falszywe(pomiary.wariant == wariant) > 0), miary.wariant);

    miary.spelnia = miary.d_mAP50_dol >= -cfg.MARGINES_SPADKU & miary.d_recall_dol >= -cfg.MARGINES_SPADKU;
    jpegSpelnia = miary.spelnia(2:end);
    ostatnieNiespelniajace = find(~jpegSpelnia, 1, 'last');   % ostatnie Q, ktore nie spelnia warunku
    if isempty(ostatnieNiespelniajace), ostatnieNiespelniajace = 0; end
    if ostatnieNiespelniajace == numel(jakosci)
        minimalnaJakosc = NaN;
    else
        minimalnaJakosc = jakosci(ostatnieNiespelniajace + 1);
    end
end

function wynik = miaryDetekcji(detekcje, liczbaWadCoco, klasy, progDecyzji, wagiObrazow)
% Miary detekcji z wagami obrazow (wagi = krotnosci w bootstrapie).
% detekcje: tabela pewnosc, klasa, TP, obraz (indeks); liczbaWadCoco: obrazy x klasy
% wynik: AP50 (1 x klasy), mAP50, precision, recall (mikro, przy progu)
    if nargin < 5, wagiObrazow = ones(size(liczbaWadCoco,1), 1); end
    [~, kolejnosc] = sort(detekcje.pewnosc, 'descend');
    wagaDetekcji = wagiObrazow(detekcje.obraz(kolejnosc));  wagaDetekcji = wagaDetekcji(:);
    trafneWazone = detekcje.TP(kolejnosc) .* wagaDetekcji;
    klasaDetekcji = detekcje.klasa(kolejnosc);
    pewnosc = detekcje.pewnosc(kolejnosc);
    liczbaWadKlasy = sum(liczbaWadCoco .* wagiObrazow, 1);
    wynik.AP50 = nan(1, numel(klasy));
    for nrKlasy = 1:numel(klasy)
        tejKlasy = klasaDetekcji == klasy(nrKlasy);
        trafneNarastajaco = cumsum(trafneWazone(tejKlasy));
        krzywaPrecision = trafneNarastajaco ./ max(cumsum(wagaDetekcji(tejKlasy)), eps);
        krzywaPrecision = flipud(cummax(flipud(krzywaPrecision)));
        if liczbaWadKlasy(nrKlasy) > 0
            wynik.AP50(nrKlasy) = sum(diff([0; trafneNarastajaco / liczbaWadKlasy(nrKlasy)]) .* krzywaPrecision);
        end
    end
    wynik.mAP50 = mean(wynik.AP50, 'omitnan');
    powyzejProgu = pewnosc >= progDecyzji;
    wynik.precision = sum(trafneWazone(powyzejProgu)) / max(sum(wagaDetekcji(powyzejProgu)), eps);
    wynik.recall = sum(trafneWazone(powyzejProgu)) / sum(liczbaWadKlasy);
end
