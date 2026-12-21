function [ocena, detekcje] = dd_ocena_detekcji(folderObrazow, model, czescZbioru, katalogWynikow, maksObrazow)
% Ocena detekcji na oryginalach wzgledem COCO (IoU >= 0,5 i zgodna klasa).
% czescZbioru: "test" (domyslnie) albo "walidacja". Gdy podano katalogWynikow,
% zapisuje tam detekcja_ocena.csv, detekcja_lista.csv i kilka podgladow.
% ocena: tabela klasa, wady, AP50, precision, recall, F1 (wiersz RAZEM = mAP50/mikro)
    if nargin < 3 || isempty(czescZbioru), czescZbioru = "test"; end
    if nargin < 4, katalogWynikow = ''; end
    if nargin < 5, maksObrazow = Inf; end
    LICZBA_PODGLADOW = 4;

    [zbior, klasy] = dd_wczytaj_coco(folderObrazow);
    zbior = zbior([zbior.czesc] == czescZbioru);
    zbior = zbior(1:min(end, maksObrazow));
    detekcje = table();
    czasyDetekcji = zeros(numel(zbior), 1);
    liczbaWadKlasy = zeros(1, numel(klasy));
    for nrObrazu = 1:numel(zbior)
        obraz = imread(fullfile(folderObrazow, zbior(nrObrazu).plik));
        stoper = tic;
        detekcjeObrazu = dd_detekcja(obraz, model, 0.02);
        czasyDetekcji(nrObrazu) = toc(stoper);
        prostokatyWzorca = zbior(nrObrazu).bbox;  klasyWzorca = klasy(zbior(nrObrazu).klasa).';
        liczbaWadKlasy = liczbaWadKlasy + sum(klasyWzorca == klasy, 1);
        detekcjeObrazu.TP = dd_dopasuj(detekcjeObrazu, prostokatyWzorca, klasyWzorca);
        detekcjeObrazu.plik = repmat(string(zbior(nrObrazu).plik), height(detekcjeObrazu), 1);
        detekcje = [detekcje; detekcjeObrazu]; %#ok<AGROW>
        if ~isempty(katalogWynikow) && nrObrazu <= LICZBA_PODGLADOW
            podglad(obraz, detekcjeObrazu(detekcjeObrazu.pewnosc >= model.prog, :), prostokatyWzorca, klasyWzorca, ...
                fullfile(katalogWynikow, "detekcja_" + erase(zbior(nrObrazu).plik, ".png") + ".png"));
        end
    end

    ocena = table();
    for nrKlasy = 1:numel(klasy)
        ocena = [ocena; wierszOceny(klasy(nrKlasy), detekcje(detekcje.klasa == klasy(nrKlasy), :), ...
            liczbaWadKlasy(nrKlasy), model.prog)]; %#ok<AGROW>
    end
    razem = wierszOceny("RAZEM", detekcje, sum(liczbaWadKlasy), model.prog);
    razem.AP50 = mean(ocena.AP50);           % mAP50 = srednia z klas
    ocena = [ocena; razem];
    ocena.Properties.UserData.czasMediana = median(czasyDetekcji);
    fprintf('Detekcja (%s): %d obrazow, mAP50 = %.3f, prog = %.2f, mediana %.2f s/obraz\n', ...
        czescZbioru, numel(zbior), razem.AP50, model.prog, median(czasyDetekcji));
    if ~isempty(katalogWynikow)
        writetable(ocena, fullfile(katalogWynikow, 'detekcja_ocena.csv'));
        writetable(splitvars(detekcje(detekcje.pewnosc >= model.prog, :), 'bbox', ...
            'NewVariableNames', {'x','y','w','h'}), fullfile(katalogWynikow, 'detekcja_lista.csv'));
    end
end

function wiersz = wierszOceny(nazwaKlasy, detekcje, liczbaWad, progPewnosci)
% AP50 (pole pod krzywa precision-recall) oraz precision, recall i F1 przy progu.
    detekcje = sortrows(detekcje, 'pewnosc', 'descend');
    trafneNarastajaco = cumsum(detekcje.TP);
    krzywaPrecision = trafneNarastajaco ./ max((1:height(detekcje)).', 1);
    krzywaRecall = trafneNarastajaco / max(liczbaWad, 1);
    krzywaPrecision = flipud(cummax(flipud(krzywaPrecision)));
    AP = sum(diff([0; krzywaRecall]) .* krzywaPrecision);
    powyzejProgu = detekcje.pewnosc >= progPewnosci;
    precision = sum(detekcje.TP & powyzejProgu) / max(sum(powyzejProgu), 1);
    recall = sum(detekcje.TP & powyzejProgu) / max(liczbaWad, 1);
    wiersz = table(nazwaKlasy, liczbaWad, AP, precision, recall, ...
        2*precision*recall / max(precision + recall, eps), 'VariableNames', ...
        {'klasa', 'wady', 'AP50', 'precision', 'recall', 'F1'});
end

function podglad(obraz, detekcje, prostokatyWzorca, klasyWzorca, plik)
% Biale przerywane = wzorzec COCO, czerwone = detekcja
    rysunek = figure('Visible', 'off', 'Position', [0 0 1000 1000]);
    imshow(obraz, 'Border', 'tight'); hold on;
    for nrWady = 1:size(prostokatyWzorca,1)
        rectangle('Position', prostokatyWzorca(nrWady,:), 'EdgeColor', 'w', 'LineWidth', 3, 'LineStyle', '--');
        text(prostokatyWzorca(nrWady,1), prostokatyWzorca(nrWady,2)+prostokatyWzorca(nrWady,4)+22, ...
            klasyWzorca(nrWady), 'Color', 'w', 'FontWeight', 'bold');
    end
    for nrDetekcji = 1:height(detekcje)
        rectangle('Position', detekcje.bbox(nrDetekcji,:), 'EdgeColor', 'r', 'LineWidth', 2);
        text(detekcje.bbox(nrDetekcji,1), detekcje.bbox(nrDetekcji,2)-18, ...
            sprintf('%s %.2f', detekcje.klasa(nrDetekcji), detekcje.pewnosc(nrDetekcji)), ...
            'Color', 'r', 'FontWeight', 'bold');
    end
    exportgraphics(rysunek, plik, 'Resolution', 100);
    close(rysunek);
end
