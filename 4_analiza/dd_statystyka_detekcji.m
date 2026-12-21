function [K, qMin] = dd_statystyka_detekcji(B, cfg)
% Miary detekcji w funkcji jakosci JPEG z 95% przedzialami ufnosci (bootstrap).
% Losowane sa cale obrazy, te same dla kazdego Q, wiec roznice wzgledem
% oryginalu sa parowane. qMin: najmniejsze Q, dla ktorego (i dla wszystkich
% wyzszych) dolna granica przedzialu spadku mAP50 i recall >= -MARGINES_SPADKU.
    Q = sort(cfg.JAKOSCI_JPEG);
    war = ["oryginal", "JPEG_" + Q];
    nV = numel(war);  nI = size(B.nGT, 1);  nB = cfg.BOOTSTRAP;
    strumien = RandStream('mt19937ar', 'Seed', 1);
    wagi = zeros(nI, nB);
    for b = 1:nB
        wagi(:,b) = accumarray(randi(strumien, nI, nI, 1), 1, [nI 1]);
    end

    miary = ["mAP50", "recall", "precision"];
    P = zeros(nV, 3);  R = zeros(nV, 3, nB);  AP = zeros(nV, numel(B.klasy));
    for v = 1:nV
        D = B.det(B.det.wariant == war(v), {'pewnosc','klasa','TP','obraz'});
        m = miaryDetekcji(D, B.nGT, B.klasy, B.prog);
        P(v,:) = [m.mAP50, m.recall, m.precision];  AP(v,:) = m.AP50;
        for b = 1:nB
            m = miaryDetekcji(D, B.nGT, B.klasy, B.prog, wagi(:,b));
            R(v,:,b) = [m.mAP50, m.recall, m.precision];
        end
    end

    K = table(war.', [NaN, Q].', 'VariableNames', {'wariant', 'Q'});
    for j = 1:3
        pu = prctile(squeeze(R(:,j,:)), [2.5 97.5], 2);
        K.(miary(j)) = P(:,j);
        K.(miary(j) + "_dol") = pu(:,1);  K.(miary(j) + "_gora") = pu(:,2);
    end
    for j = 1:2
        r = squeeze(R(:,j,:) - R(1,j,:));
        pu = prctile(r, [2.5 97.5], 2);
        K.("d_" + miary(j)) = P(:,j) - P(1,j);
        K.("d_" + miary(j) + "_dol") = pu(:,1);  K.("d_" + miary(j) + "_gora") = pu(:,2);
    end
    for k = 1:numel(B.klasy), K.("AP50_" + B.klasy(k)) = AP(:,k); end
    p = B.pomiary;
    K.plytki_NOK_proc = arrayfun(@(w) 100*mean(p.decyzja(p.wariant == w) == "NOK"), K.wariant);
    % Brak plytek bez wad: przyblizenie falszywego alarmu = plytki, na ktorych
    % siec wskazala wade w miejscu (lub klasie) niezgodnym z COCO.
    K.plytki_z_falszywa_proc = arrayfun(@(w) 100*mean(p.falszywe(p.wariant == w) > 0), K.wariant);

    K.spelnia = K.d_mAP50_dol >= -cfg.MARGINES_SPADKU & K.d_recall_dol >= -cfg.MARGINES_SPADKU;
    dobre = K.spelnia(2:end);
    ost = find(~dobre, 1, 'last');       % ostatnie Q, ktore nie spelnia warunku
    if isempty(ost), ost = 0; end
    if ost == numel(Q), qMin = NaN; else, qMin = Q(ost + 1); end
end

function m = miaryDetekcji(det, nGT, klasy, prog, waga)
% Miary detekcji z wagami obrazow (wagi = krotnosci w bootstrapie).
% det: tabela pewnosc, klasa, TP, obraz (indeks); nGT: obrazy x klasy
% m: AP50 (1 x klasy), mAP50, precision, recall (mikro, przy progu)
    if nargin < 5, waga = ones(size(nGT,1), 1); end
    [~, por] = sort(det.pewnosc, 'descend');
    w = waga(det.obraz(por));  w = w(:);
    tp = det.TP(por) .* w;  kl = det.klasa(por);  pew = det.pewnosc(por);
    n = sum(nGT .* waga, 1);
    m.AP50 = nan(1, numel(klasy));
    for k = 1:numel(klasy)
        z = kl == klasy(k);
        ctp = cumsum(tp(z));
        prec = ctp ./ max(cumsum(w(z)), eps);
        prec = flipud(cummax(flipud(prec)));
        if n(k) > 0, m.AP50(k) = sum(diff([0; ctp / n(k)]) .* prec); end
    end
    m.mAP50 = mean(m.AP50, 'omitnan');
    z = pew >= prog;
    m.precision = sum(tp(z)) / max(sum(w(z)), eps);
    m.recall = sum(tp(z)) / sum(n);
end
