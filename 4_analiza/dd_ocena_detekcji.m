function [W, det] = dd_ocena_detekcji(folder, model, czesc, katalog, maxObrazow)
% Ocena detekcji na oryginalach wzgledem COCO (IoU >= 0,5 i zgodna klasa).
% czesc: "test" (domyslnie) albo "walidacja". Gdy podano katalog, zapisuje tam
% detekcja_ocena.csv, detekcja_lista.csv i kilka podgladow.
% W: tabela klasa, wady, AP50, precision, recall, F1 (wiersz RAZEM = mAP50/mikro)
    if nargin < 3 || isempty(czesc), czesc = "test"; end
    if nargin < 4, katalog = ''; end
    if nargin < 5, maxObrazow = Inf; end
    LICZBA_PODGLADOW = 4;

    [zbior, klasy] = dd_wczytaj_coco(folder);
    zbior = zbior([zbior.czesc] == czesc);
    zbior = zbior(1:min(end, maxObrazow));
    det = table();
    czas = zeros(numel(zbior), 1);
    nGT = zeros(1, numel(klasy));
    for i = 1:numel(zbior)
        I = imread(fullfile(folder, zbior(i).plik));
        t = tic;
        D = dd_detekcja(I, model, 0.02);
        czas(i) = toc(t);
        GT = zbior(i).bbox;  kg = klasy(zbior(i).klasa).';
        nGT = nGT + sum(kg == klasy, 1);
        D.TP = dd_dopasuj(D, GT, kg);
        D.plik = repmat(string(zbior(i).plik), height(D), 1);
        det = [det; D]; %#ok<AGROW>
        if ~isempty(katalog) && i <= LICZBA_PODGLADOW
            podglad(I, D(D.pewnosc >= model.prog, :), GT, kg, ...
                fullfile(katalog, "detekcja_" + erase(zbior(i).plik, ".png") + ".png"));
        end
    end

    W = table();
    for k = 1:numel(klasy)
        W = [W; wiersz(klasy(k), det(det.klasa == klasy(k), :), nGT(k), model.prog)]; %#ok<AGROW>
    end
    R = wiersz("RAZEM", det, sum(nGT), model.prog);
    R.AP50 = mean(W.AP50);           % mAP50 = srednia z klas
    W = [W; R];
    W.Properties.UserData.czasMediana = median(czas);
    fprintf('Detekcja (%s): %d obrazow, mAP50 = %.3f, prog = %.2f, mediana %.2f s/obraz\n', ...
        czesc, numel(zbior), R.AP50, model.prog, median(czas));
    if ~isempty(katalog)
        writetable(W, fullfile(katalog, 'detekcja_ocena.csv'));
        writetable(splitvars(det(det.pewnosc >= model.prog, :), 'bbox', ...
            'NewVariableNames', {'x','y','w','h'}), fullfile(katalog, 'detekcja_lista.csv'));
    end
end

function R = wiersz(nazwa, D, n, prog)
    D = sortrows(D, 'pewnosc', 'descend');
    tp = cumsum(D.TP);  prec = tp ./ max((1:height(D)).', 1);  rec = tp / max(n, 1);
    prec = flipud(cummax(flipud(prec)));
    AP = sum(diff([0; rec]) .* prec);
    z = D.pewnosc >= prog;
    P = sum(D.TP & z) / max(sum(z), 1);  Rc = sum(D.TP & z) / max(n, 1);
    R = table(nazwa, n, AP, P, Rc, 2*P*Rc / max(P + Rc, eps), 'VariableNames', ...
        {'klasa', 'wady', 'AP50', 'precision', 'recall', 'F1'});
end

function podglad(I, D, GT, kg, plik)
% Biale przerywane = wzorzec COCO, czerwone = detekcja
    f = figure('Visible', 'off', 'Position', [0 0 1000 1000]);
    imshow(I, 'Border', 'tight'); hold on;
    for g = 1:size(GT,1)
        rectangle('Position', GT(g,:), 'EdgeColor', 'w', 'LineWidth', 3, 'LineStyle', '--');
        text(GT(g,1), GT(g,2)+GT(g,4)+22, kg(g), 'Color', 'w', 'FontWeight', 'bold');
    end
    for d = 1:height(D)
        rectangle('Position', D.bbox(d,:), 'EdgeColor', 'r', 'LineWidth', 2);
        text(D.bbox(d,1), D.bbox(d,2)-18, sprintf('%s %.2f', D.klasa(d), D.pewnosc(d)), ...
            'Color', 'r', 'FontWeight', 'bold');
    end
    exportgraphics(f, plik, 'Resolution', 100);
    close(f);
end
