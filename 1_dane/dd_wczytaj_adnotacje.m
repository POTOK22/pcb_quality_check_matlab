function prostokatyWad = dd_wczytaj_adnotacje(folderObrazow)
% Wczytuje prostokaty defektow (bbox) z plikow COCO JSON.
% Klucz mapy: nazwa pliku obrazu (male litery), wartosc: macierz Nx4 bbox.
    prostokatyWad = containers.Map('KeyType', 'char', 'ValueType', 'any');
    plikiJson = dir(fullfile(folderObrazow, '**', '*.json'));
    if isempty(plikiJson)
        plikiJson = dir(fullfile(fileparts(folderObrazow), '*.json'));
    end
    for nrPliku = 1:numel(plikiJson)
        sciezkaJson = fullfile(plikiJson(nrPliku).folder, plikiJson(nrPliku).name);
        try
            coco = jsondecode(fileread(sciezkaJson));
            if ~isstruct(coco) || ~isfield(coco,'images') || ...
                    ~isfield(coco,'annotations'), continue; end
            nazwaObrazuPoId = containers.Map('KeyType', 'char', 'ValueType', 'char');
            for nrObrazu = 1:numel(coco.images)
                obrazCoco = coco.images(nrObrazu);
                [~, nazwaBezRozszerzenia, rozszerzenie] = fileparts(char(obrazCoco.file_name));
                nazwaObrazuPoId(char(string(obrazCoco.id))) = lower([nazwaBezRozszerzenia rozszerzenie]);
            end
            for nrAdnotacji = 1:numel(coco.annotations)
                adnotacja = coco.annotations(nrAdnotacji);
                idObrazu = char(string(adnotacja.image_id));
                if ~isKey(nazwaObrazuPoId, idObrazu) || ~isfield(adnotacja,'bbox'), continue; end
                nazwaObrazu = nazwaObrazuPoId(idObrazu);
                prostokat = double(adnotacja.bbox);
                if numel(prostokat) ~= 4 || any(~isfinite(prostokat)), continue; end
                if isKey(prostokatyWad, nazwaObrazu)
                    poprzednie = prostokatyWad(nazwaObrazu);
                    prostokatyWad(nazwaObrazu) = [poprzednie; reshape(prostokat,1,4)];
                else
                    prostokatyWad(nazwaObrazu) = reshape(prostokat,1,4);
                end
            end
        catch ME
            warning('Nie mozna przetworzyc JSON %s: %s', sciezkaJson, ME.message);
        end
    end
end
