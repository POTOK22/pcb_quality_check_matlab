function detekcje = dd_detekcja(obraz, model, progPewnosci)
% Wykrywa wady na jednym obrazie PCB (uint8/uint16, szary lub RGB).
% model: struktura z dd_model_detekcji.mat (patrz dd_trenuj_detektor)
% progPewnosci: minimalna pewnosc; domyslnie prog dobrany na walidacji
% detekcje: tabela bbox ([x y w h] w pikselach obrazu, od 0 jak w COCO), klasa, pewnosc
    if nargin < 3, progPewnosci = model.prog; end
    NMS_IOU = 0.5;
    KROK_SIATKI = 8;                     % piksele wejscia sieci na komorke wyjscia

    obraz = im2uint8(obraz);
    if size(obraz,3) == 1, obraz = repmat(obraz, 1, 1, 3); end
    wejscie = imresize(obraz, model.skala);
    wysokosc = ceil(size(wejscie,1)/16)*16;  szerokosc = ceil(size(wejscie,2)/16)*16;
    wejscie = padarray(wejscie, [wysokosc - size(wejscie,1), szerokosc - size(wejscie,2)], 'replicate', 'post');
    wejscie = dlarray(single(wejscie) - model.srednia, 'SSCB');

    wyjscie = extractdata(predict(model.net, wejscie));
    [srodekX, srodekY] = meshgrid(((1:size(wyjscie,2)) - 0.5) * KROK_SIATKI, ...
        ((1:size(wyjscie,1)) - 0.5) * KROK_SIATKI);
    odleglosciKrawedzi = exp(min(wyjscie(:,:,1:4), 6)) * KROK_SIATKI;   % lewo, gora, prawo, dol
    sigmoida = @(v) 1 ./ (1 + exp(-v));
    [pewnoscKlasy, indeksKlasy] = max(sigmoida(wyjscie(:,:,6:end)), [], 3);
    pewnosc = sigmoida(wyjscie(:,:,5)) .* pewnoscKlasy;

    powyzejProgu = pewnosc(:) >= progPewnosci;
    odleglosciKrawedzi = reshape(odleglosciKrawedzi, [], 4);
    narozniki = [srodekX(:) - odleglosciKrawedzi(:,1), srodekY(:) - odleglosciKrawedzi(:,2), ...
        srodekX(:) + odleglosciKrawedzi(:,3), srodekY(:) + odleglosciKrawedzi(:,4)] / model.skala;
    narozniki = double(narozniki(powyzejProgu,:));
    pewnosci = double(pewnosc(powyzejProgu));
    klasyDetekcji = indeksKlasy(powyzejProgu);
    narozniki(:,[1 3]) = min(max(narozniki(:,[1 3]), 0), size(obraz,2));
    narozniki(:,[2 4]) = min(max(narozniki(:,[2 4]), 0), size(obraz,1));

    % NMS: zostaje najpewniejszy z nakladajacych sie prostokatow
    [pewnosci, kolejnosc] = sort(pewnosci(:), 'descend');
    narozniki = narozniki(kolejnosc,:);
    klasyDetekcji = klasyDetekcji(kolejnosc);  klasyDetekcji = klasyDetekcji(:);
    zostaw = true(numel(pewnosci), 1);
    prostokaty = [narozniki(:,1:2), narozniki(:,3:4) - narozniki(:,1:2)];   % [x y w h]
    for nrDetekcji = 1:numel(pewnosci)
        if ~zostaw(nrDetekcji), continue; end
        pozostale = (nrDetekcji+1:numel(pewnosci)).';
        pozostale = pozostale(zostaw(pozostale));
        zostaw(pozostale(dd_iou(prostokaty(nrDetekcji,:), prostokaty(pozostale,:)) > NMS_IOU)) = false;
    end
    detekcje = table(prostokaty(zostaw,:), reshape(model.klasy(klasyDetekcji(zostaw)), [], 1), pewnosci(zostaw), ...
        'VariableNames', {'bbox', 'klasa', 'pewnosc'});
end
