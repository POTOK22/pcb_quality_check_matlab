function ok = dd_test_zgodnosci(katalogNowy, katalogWzorzec)
% Test regresji: porownuje pliki CSV z dwoch folderow wynikow.
% Uzycie: dd_test_zgodnosci  - dwa najnowsze kompletne foldery wyniki/DefectDet_wyniki_*
%         dd_test_zgodnosci(nowy, wzorzec)
% Zwraca true, gdy wszystkie porownywane pliki sa zgodne (tolerancja 1e-9).
    if nargin < 2
        baza = fileparts(mfilename('fullpath'));
        d = dir(fullfile(baza, dd_konfiguracja().FOLDER_WYNIKOW, 'DefectDet_wyniki_*'));
        d = d([d.isdir]);
        d = d(arrayfun(@(x) exist(fullfile(x.folder, x.name, ...
            'wyniki_szczegolowe.csv'), 'file') == 2, d));
        if numel(d) < 2
            error('Potrzebne sa co najmniej 2 kompletne foldery wynikow.');
        end
        [~, k] = sort({d.name});
        d = d(k);
        katalogNowy = fullfile(d(end).folder, d(end).name);
        katalogWzorzec = fullfile(d(end-1).folder, d(end-1).name);
    end
    fprintf('Nowy:    %s\nWzorzec: %s\n', katalogNowy, katalogWzorzec);

    pliki = {'wyniki_szczegolowe.csv', 'statystyka.csv', 'kompromis_JPEG.csv'};
    ok = true;
    for f = 1:numel(pliki)
        A = readtable(fullfile(katalogNowy, pliki{f}));
        B = readtable(fullfile(katalogWzorzec, pliki{f}));
        zgodny = isequal(size(A), size(B)) && ...
            isequal(A.Properties.VariableNames, B.Properties.VariableNames);
        if zgodny
            for v = 1:width(A)
                a = A{:, v}; b = B{:, v};
                if isnumeric(a) || islogical(a)
                    a = double(a); b = double(b);
                    rowne = (abs(a - b) <= 1e-9 * max(1, abs(b))) | ...
                        (isnan(a) & isnan(b)) | (a == b);
                    if ~all(rowne)
                        zgodny = false;
                        fprintf('  %s: rozni sie kolumna %s\n', pliki{f}, ...
                            A.Properties.VariableNames{v});
                    end
                elseif ~isequal(string(a), string(b))
                    zgodny = false;
                    fprintf('  %s: rozni sie kolumna %s\n', pliki{f}, ...
                        A.Properties.VariableNames{v});
                end
            end
        else
            fprintf('  %s: inny rozmiar lub kolumny\n', pliki{f});
        end
        if zgodny, wynik = 'OK'; else, wynik = 'ROZNICA'; end
        fprintf('%-24s %s\n', pliki{f}, wynik);
        ok = ok && zgodny;
    end
    if ok
        disp('TEST ZGODNOSCI: OK');
    else
        disp('TEST ZGODNOSCI: WYKRYTO ROZNICE');
    end
end
