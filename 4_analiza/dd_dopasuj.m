function TP = dd_dopasuj(D, GT, klasaGT)
% Ktore detekcje sa trafne: IoU >= 0,5 i ta sama klasa, kazda wada tylko raz.
% D musi byc posortowane malejaco po pewnosci (tak zwraca dd_detekcja).
    M = dd_iou(D.bbox, GT) .* (D.klasa == reshape(klasaGT, 1, []));
    uzyte = false(1, size(GT,1));
    TP = false(height(D), 1);
    for d = 1:height(D)
        [v, g] = max(M(d,:) .* ~uzyte);
        if v >= 0.5, TP(d) = true; uzyte(g) = true; end
    end
end
