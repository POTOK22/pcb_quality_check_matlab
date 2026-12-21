function [pliki, folder] = dd_akwizycja(cfg)
% Zrodlo obrazow (symulowana kamera): folder ze zdjeciami PCB i lista plikow PNG.
% Folder z cfg.FOLDER_OBRAZOW (wzgledem folderu DefectDet albo pelna sciezka);
% gdy pusty lub go brak - okno wyboru. Pusta lista = uzytkownik anulowal.
    pliki = [];
    folder = znajdzFolder(cfg.FOLDER_OBRAZOW);
    if isempty(folder)
        folder = uigetdir(pwd, 'Wybierz folder z obrazami PNG zbioru DefectDet');
        if isequal(folder, 0)
            disp('Nie wybrano folderu. Koniec.');
            return;
        end
    end
    fprintf('Folder obrazow: %s\n', folder);

    pliki = dir(fullfile(folder, '**', '*.png'));
    pliki = pliki(~[pliki.isdir]);
    sciezki = arrayfun(@(f) fullfile(f.folder, f.name), pliki, 'UniformOutput', false);
    [~, unikalne] = unique(sciezki, 'stable');
    pliki = pliki(unikalne);

    % maski i etykiety to nie zdjecia
    podfolder = lower(strrep({pliki.folder}, '\', '/'));
    toMaska = ~cellfun(@isempty, regexp(podfolder, '/(masks?|labels?|annotations?|ground_truth)(/|$)', 'once'));
    pliki = pliki(~toMaska(:));

    if isempty(pliki)
        error('Nie znaleziono zdjec PNG w %s.', folder);
    end
    pliki = pliki(1:min(cfg.LICZBA_OBRAZOW, numel(pliki)));
end

function folder = znajdzFolder(nazwa)
    folder = '';
    if isempty(nazwa), return; end
    korzen = fileparts(fileparts(mfilename('fullpath')));
    if exist(fullfile(korzen, nazwa), 'dir')
        folder = fullfile(korzen, nazwa);
    elseif exist(nazwa, 'dir')
        folder = nazwa;
    else
        warning('Brak folderu %s - wybierz folder recznie.', nazwa);
    end
end
