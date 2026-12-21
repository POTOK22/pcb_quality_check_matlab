function folderGlowny = dd_sciezki()
% Dodaje foldery blokow systemu do sciezki MATLAB i zwraca folder glowny.
% Wywoluja ja DefectDet_main i testy, wiec wystarczy uruchomic je z folderu DefectDet.
    folderGlowny = fileparts(mfilename('fullpath'));
    if exist(fullfile(folderGlowny, 'dd_kompresja.m'), 'file')
        error(['W folderze glownym leza jeszcze stare pliki dd_*.m. ' ...
            'Uruchom raz: uporzadkuj_folder']);
    end
    BLOKI = {'1_dane', '2_transmisja', '3_detekcja', '4_analiza', '5_raport'};
    foldery = fullfile(folderGlowny, BLOKI);
    addpath(foldery{:});
end
