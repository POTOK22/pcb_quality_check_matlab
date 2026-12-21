function czyTrafna = dd_dopasuj(detekcje, prostokatyWzorca, klasyWzorca)
% Ktore detekcje sa trafne: IoU >= 0,5 i ta sama klasa, kazda wada tylko raz.
% detekcje musza byc posortowane malejaco po pewnosci (tak zwraca dd_detekcja).
    iouZgodnejKlasy = dd_iou(detekcje.bbox, prostokatyWzorca) .* ...
        (detekcje.klasa == reshape(klasyWzorca, 1, []));
    wadaUzyta = false(1, size(prostokatyWzorca,1));
    czyTrafna = false(height(detekcje), 1);
    for nrDetekcji = 1:height(detekcje)
        [najlepszeIou, nrWady] = max(iouZgodnejKlasy(nrDetekcji,:) .* ~wadaUzyta);
        if najlepszeIou >= 0.5, czyTrafna(nrDetekcji) = true; wadaUzyta(nrWady) = true; end
    end
end
