function korzen = dd_sciezki()
% Dodaje foldery blokow systemu do sciezki MATLAB i zwraca folder glowny.
% Wywoluja ja DefectDet_main i testy, wiec wystarczy uruchomic je z folderu DefectDet.
    korzen = fileparts(mfilename('fullpath'));
    if exist(fullfile(korzen, 'dd_kompresja.m'), 'file')
        error(['W folderze glownym leza jeszcze stare pliki dd_*.m. ' ...
            'Uruchom raz: uporzadkuj_folder']);
    end
    BLOKI = {'1_dane', '2_transmisja', '3_detekcja', '4_analiza', '5_raport'};
    foldery = fullfile(korzen, BLOKI);
    addpath(foldery{:});
end
