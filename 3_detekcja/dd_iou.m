function iou = dd_iou(prostokatyA, prostokatyB)
% IoU (pole czesci wspolnej / pole sumy) kazdy z kazdym:
% prostokatyA (Nx4), prostokatyB (Mx4) w formacie [x y w h] -> macierz NxM.
    szerokoscCzesciWspolnej = min(prostokatyA(:,1)+prostokatyA(:,3), (prostokatyB(:,1)+prostokatyB(:,3)).') ...
        - max(prostokatyA(:,1), prostokatyB(:,1).');
    wysokoscCzesciWspolnej = min(prostokatyA(:,2)+prostokatyA(:,4), (prostokatyB(:,2)+prostokatyB(:,4)).') ...
        - max(prostokatyA(:,2), prostokatyB(:,2).');
    poleCzesciWspolnej = max(szerokoscCzesciWspolnej, 0) .* max(wysokoscCzesciWspolnej, 0);
    poleSumy = prostokatyA(:,3).*prostokatyA(:,4) + (prostokatyB(:,3).*prostokatyB(:,4)).' - poleCzesciWspolnej;
    iou = poleCzesciWspolnej ./ max(poleSumy, eps);
end
