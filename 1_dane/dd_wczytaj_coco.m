function [zbior, klasy] = dd_wczytaj_coco(folder)
% Wczytuje COCO razem z klasami i dzieli zbior na trening/walidacja/test.
% Podzial idzie po PROJEKCIE plytki (numer na poczatku oryginalnej nazwy),
% wiec ten sam wzor sciezek nigdy nie trafia jednoczesnie do treningu i testu.
% zbior(i): plik, projekt, czesc, bbox (Nx4 [x y w h], piksele od 0), klasa (Nx1)
    PROJEKTY_TEST = [19 48 100];
    PROJEKTY_WALIDACJA = [17 81];

    A = jsondecode(fileread(fullfile(folder, 'defect_annotations.json')));
    klasy = string({A.categories.name});
    idKlas = [A.categories.id];
    idObr = [A.annotations.image_id];
    zbior = struct('plik', {}, 'projekt', {}, 'czesc', {}, 'bbox', {}, 'klasa', {});
    for i = 1:numel(A.images)
        im = A.images(i);
        if iscell(A.images), im = A.images{i}; end
        ann = A.annotations(idObr == im.id);
        p = sscanf(im.extra.name, '%d', 1);
        z.plik = im.file_name;
        z.projekt = p;
        z.czesc = "trening";
        if any(p == PROJEKTY_TEST), z.czesc = "test"; end
        if any(p == PROJEKTY_WALIDACJA), z.czesc = "walidacja"; end
        z.bbox = reshape(double([ann.bbox]), 4, []).';
        [~, kl] = ismember([ann.category_id], idKlas);
        z.klasa = kl(:);
        zbior(end+1, 1) = z; %#ok<AGROW>
    end
end
