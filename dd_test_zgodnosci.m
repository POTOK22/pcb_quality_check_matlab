function ok = dd_test_zgodnosci(katalogNowy, katalogWzorzec)
% Test regresji: porownuje pliki CSV z dwoch folderow wynikow.
% Uzycie: dd_test_zgodnosci  - dwa najnowsze kompletne foldery wyniki/DefectDet_wyniki_*
%         dd_test_zgodnosci(nowy, wzorzec)
% Zwraca true, gdy wszystkie porownywane pliki sa zgodne (tolerancja 1e-9).
    if nargin < 2
        folderGlowny = fileparts(mfilename('fullpath'));
        folderyWynikow = dir(fullfile(folderGlowny, dd_konfiguracja().FOLDER_WYNIKOW, 'DefectDet_wyniki_*'));
        folderyWynikow = folderyWynikow([folderyWynikow.isdir]);
        folderyWynikow = folderyWynikow(arrayfun(@(folder) exist(fullfile(folder.folder, folder.name, ...
            'wyniki_szczegolowe.csv'), 'file') == 2, folderyWynikow));
        if numel(folderyWynikow) < 2
            error('Potrzebne sa co najmniej 2 kompletne foldery wynikow.');
        end
        [~, kolejnosc] = sort({folderyWynikow.name});
        folderyWynikow = folderyWynikow(kolejnosc);
        katalogNowy = fullfile(folderyWynikow(end).folder, folderyWynikow(end).name);
        katalogWzorzec = fullfile(folderyWynikow(end-1).folder, folderyWynikow(end-1).name);
    end
    fprintf('Nowy:    %s\nWzorzec: %s\n', katalogNowy, katalogWzorzec);

    pliki = {'wyniki_szczegolowe.csv', 'statystyka.csv', 'kompromis_JPEG.csv'};
    ok = true;
    for nrPliku = 1:numel(pliki)
        tabelaNowa = readtable(fullfile(katalogNowy, pliki{nrPliku}));
        tabelaWzorzec = readtable(fullfile(katalogWzorzec, pliki{nrPliku}));
        zgodny = isequal(size(tabelaNowa), size(tabelaWzorzec)) && ...
            isequal(tabelaNowa.Properties.VariableNames, tabelaWzorzec.Properties.VariableNames);
        if zgodny
            for nrKolumny = 1:width(tabelaNowa)
                kolumnaNowa = tabelaNowa{:, nrKolumny}; kolumnaWzorca = tabelaWzorzec{:, nrKolumny};
                if isnumeric(kolumnaNowa) || islogical(kolumnaNowa)
                    kolumnaNowa = double(kolumnaNowa); kolumnaWzorca = double(kolumnaWzorca);
                    rowne = (abs(kolumnaNowa - kolumnaWzorca) <= 1e-9 * max(1, abs(kolumnaWzorca))) | ...
                        (isnan(kolumnaNowa) & isnan(kolumnaWzorca)) | (kolumnaNowa == kolumnaWzorca);
                    if ~all(rowne)
                        zgodny = false;
                        fprintf('  %s: rozni sie kolumna %s\n', pliki{nrPliku}, ...
                            tabelaNowa.Properties.VariableNames{nrKolumny});
                    end
                elseif ~isequal(string(kolumnaNowa), string(kolumnaWzorca))
                    zgodny = false;
                    fprintf('  %s: rozni sie kolumna %s\n', pliki{nrPliku}, ...
                        tabelaNowa.Properties.VariableNames{nrKolumny});
                end
            end
        else
            fprintf('  %s: inny rozmiar lub kolumny\n', pliki{nrPliku});
        end
        if zgodny, wynik = 'OK'; else, wynik = 'ROZNICA'; end
        fprintf('%-24s %s\n', pliki{nrPliku}, wynik);
        ok = ok && zgodny;
    end
    if ok
        disp('TEST ZGODNOSCI: OK');
    else
        disp('TEST ZGODNOSCI: WYKRYTO ROZNICE');
    end
end
