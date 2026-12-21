function [zbior, klasy] = dd_wczytaj_coco(folderObrazow)
% Wczytuje COCO razem z klasami i dzieli zbior na trening/walidacja/test.
% Podzial idzie po PROJEKCIE plytki (numer na poczatku oryginalnej nazwy),
% wiec ten sam wzor sciezek nigdy nie trafia jednoczesnie do treningu i testu.
% zbior(i): plik, projekt, czesc, bbox (Nx4 [x y w h], piksele od 0), klasa (Nx1)
    PROJEKTY_TEST = [19 48 100];
    PROJEKTY_WALIDACJA = [17 81];

    coco = jsondecode(fileread(fullfile(folderObrazow, 'defect_annotations.json')));
    klasy = string({coco.categories.name});
    idKategorii = [coco.categories.id];
    idObrazuAdnotacji = [coco.annotations.image_id];
    zbior = struct('plik', {}, 'projekt', {}, 'czesc', {}, 'bbox', {}, 'klasa', {});
    for nrObrazu = 1:numel(coco.images)
        obrazCoco = coco.images(nrObrazu);
        if iscell(coco.images), obrazCoco = coco.images{nrObrazu}; end
        adnotacjeObrazu = coco.annotations(idObrazuAdnotacji == obrazCoco.id);
        numerProjektu = sscanf(obrazCoco.extra.name, '%d', 1);
        element.plik = obrazCoco.file_name;
        element.projekt = numerProjektu;
        element.czesc = "trening";
        if any(numerProjektu == PROJEKTY_TEST), element.czesc = "test"; end
        if any(numerProjektu == PROJEKTY_WALIDACJA), element.czesc = "walidacja"; end
        element.bbox = reshape(double([adnotacjeObrazu.bbox]), 4, []).';
        [~, indeksKlasy] = ismember([adnotacjeObrazu.category_id], idKategorii);
        element.klasa = indeksKlasy(:);
        zbior(end+1, 1) = element; %#ok<AGROW>
    end
end
