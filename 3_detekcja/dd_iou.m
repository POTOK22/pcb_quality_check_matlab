function M = dd_iou(A, B)
% IoU kazdy z kazdym: A (Nx4), B (Mx4) w formacie [x y w h] -> macierz NxM.
    sz = min(A(:,1)+A(:,3), (B(:,1)+B(:,3)).') - max(A(:,1), B(:,1).');
    wy = min(A(:,2)+A(:,4), (B(:,2)+B(:,4)).') - max(A(:,2), B(:,2).');
    cz = max(sz, 0) .* max(wy, 0);
    M = cz ./ max(A(:,3).*A(:,4) + (B(:,3).*B(:,4)).' - cz, eps);
end
