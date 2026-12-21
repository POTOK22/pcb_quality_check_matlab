function [pliki, folderObrazow] = dd_akwizycja(cfg)
% Zrodlo obrazow (symulowana kamera): folder ze zdjeciami PCB i lista plikow PNG.
% Folder z cfg.FOLDER_OBRAZOW (wzgledem folderu DefectDet albo pelna sciezka);
% gdy pusty lub go brak - okno wyboru. Pusta lista = uzytkownik anulowal.
    pliki = [];
    folderObrazow = znajdzFolder(cfg.FOLDER_OBRAZOW);
    if isempty(folderObrazow)
        folderObrazow = uigetdir(pwd, 'Wybierz folder z obrazami PNG zbioru DefectDet');
        if isequal(folderObrazow, 0)
            disp('Nie wybrano folderu. Koniec.');
            return;
        end
    end
    fprintf('Folder obrazow: %s\n', folderObrazow);

    pliki = dir(fullfile(folderObrazow, '**', '*.png'));
    pliki = pliki(~[pliki.isdir]);
    pelneSciezki = arrayfun(@(plik) fullfile(plik.folder, plik.name), pliki, 'UniformOutput', false);
    [~, indeksyUnikalnych] = unique(pelneSciezki, 'stable');
    pliki = pliki(indeksyUnikalnych);

    % maski i etykiety to nie zdjecia
    folderyPlikow = lower(strrep({pliki.folder}, '\', '/'));
    czyMaska = ~cellfun(@isempty, regexp(folderyPlikow, '/(masks?|labels?|annotations?|ground_truth)(/|$)', 'once'));
    pliki = pliki(~czyMaska(:));

    if isempty(pliki)
        error('Nie znaleziono zdjec PNG w %s.', folderObrazow);
    end
    pliki = pliki(1:min(cfg.LICZBA_OBRAZOW, numel(pliki)));
end

function folder = znajdzFolder(nazwaFolderu)
    folder = '';
    if isempty(nazwaFolderu), return; end
    folderGlowny = fileparts(fileparts(mfilename('fullpath')));
    if exist(fullfile(folderGlowny, nazwaFolderu), 'dir')
        folder = fullfile(folderGlowny, nazwaFolderu);
    elseif exist(nazwaFolderu, 'dir')
        folder = nazwaFolderu;
    else
        warning('Brak folderu %s - wybierz folder recznie.', nazwaFolderu);
    end
end
