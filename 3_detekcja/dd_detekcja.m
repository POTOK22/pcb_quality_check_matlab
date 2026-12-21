function D = dd_detekcja(I, model, prog)
% Wykrywa wady na jednym obrazie PCB (uint8/uint16, szary lub RGB).
% model: struktura z dd_model_detekcji.mat (patrz dd_trenuj_detektor)
% prog:  minimalna pewnosc; domyslnie prog dobrany na walidacji
% D: tabela bbox ([x y w h] w pikselach obrazu, od 0 jak w COCO), klasa, pewnosc
    if nargin < 3, prog = model.prog; end
    NMS_IOU = 0.5;

    I = im2uint8(I);
    if size(I,3) == 1, I = repmat(I, 1, 1, 3); end
    X = imresize(I, model.skala);
    h = ceil(size(X,1)/16)*16;  w = ceil(size(X,2)/16)*16;
    X = padarray(X, [h - size(X,1), w - size(X,2)], 'replicate', 'post');
    X = dlarray(single(X) - model.srednia, 'SSCB');

    Y = extractdata(predict(model.net, X));
    [gx, gy] = meshgrid(((1:size(Y,2)) - 0.5) * 8, ((1:size(Y,1)) - 0.5) * 8);
    odl = exp(min(Y(:,:,1:4), 6)) * 8;
    sig = @(v) 1 ./ (1 + exp(-v));
    [pk, kl] = max(sig(Y(:,:,6:end)), [], 3);
    pewnosc = sig(Y(:,:,5)) .* pk;

    ok = pewnosc(:) >= prog;
    odl = reshape(odl, [], 4);
    P = [gx(:) - odl(:,1), gy(:) - odl(:,2), gx(:) + odl(:,3), gy(:) + odl(:,4)] / model.skala;
    P = double(P(ok,:));  s = double(pewnosc(ok));  k = kl(ok);
    P(:,[1 3]) = min(max(P(:,[1 3]), 0), size(I,2));
    P(:,[2 4]) = min(max(P(:,[2 4]), 0), size(I,1));

    % NMS: zostaje najpewniejszy z nakladajacych sie prostokatow
    [s, por] = sort(s(:), 'descend');  P = P(por,:);  k = k(por);  k = k(:);
    zostaw = true(numel(s), 1);
    B = [P(:,1:2), P(:,3:4) - P(:,1:2)];
    for i = 1:numel(s)
        if ~zostaw(i), continue; end
        r = (i+1:numel(s)).';
        r = r(zostaw(r));
        zostaw(r(dd_iou(B(i,:), B(r,:)) > NMS_IOU)) = false;
    end
    D = table(B(zostaw,:), reshape(model.klasy(k(zostaw)), [], 1), s(zostaw), ...
        'VariableNames', {'bbox', 'klasa', 'pewnosc'});
end
