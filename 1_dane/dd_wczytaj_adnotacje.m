function mapa = dd_wczytaj_adnotacje(folder)
% Wczytuje prostokaty defektow (bbox) z plikow COCO JSON.
% Klucz mapy: nazwa pliku obrazu (male litery), wartosc: macierz Nx4 bbox.
    mapa = containers.Map('KeyType', 'char', 'ValueType', 'any');
    pliki = dir(fullfile(folder, '**', '*.json'));
    if isempty(pliki)
        pliki = dir(fullfile(fileparts(folder), '*.json'));
    end
    for f = 1:numel(pliki)
        sc = fullfile(pliki(f).folder, pliki(f).name);
        try
            A = jsondecode(fileread(sc));
            if ~isstruct(A) || ~isfield(A,'images') || ...
                    ~isfield(A,'annotations'), continue; end
            obrazPoId = containers.Map('KeyType', 'char', 'ValueType', 'char');
            for i = 1:numel(A.images)
                img = A.images(i);
                [~, nam, ext] = fileparts(char(img.file_name));
                obrazPoId(char(string(img.id))) = lower([nam ext]);
            end
            for i = 1:numel(A.annotations)
                ann = A.annotations(i);
                key = char(string(ann.image_id));
                if ~isKey(obrazPoId, key) || ~isfield(ann,'bbox'), continue; end
                name = obrazPoId(key);
                bbox = double(ann.bbox);
                if numel(bbox) ~= 4 || any(~isfinite(bbox)), continue; end
                if isKey(mapa, name)
                    poprzednie = mapa(name);
                    mapa(name) = [poprzednie; reshape(bbox,1,4)];
                else
                    mapa(name) = reshape(bbox,1,4);
                end
            end
        catch ME
            warning('Nie mozna przetworzyc JSON %s: %s', sc, ME.message);
        end
    end
end
