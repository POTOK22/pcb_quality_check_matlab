function W = dd_decyzja(D, prog, maksWad)
% Decyzja o plytce na podstawie detekcji: OK albo NOK.
% D: tabela z dd_detekcja, prog: minimalna pewnosc, maksWad: ile wad dopuszczamy (0)
% W: struktura wynik ("OK"/"NOK"), liczbaWad, klasy, maksPewnosc
    if nargin < 3, maksWad = 0; end
    D = D(D.pewnosc >= prog, :);
    W.liczbaWad = height(D);
    W.klasy = strjoin(unique(D.klasa), '+');
    if height(D) == 0, W.klasy = ""; end
    W.maksPewnosc = max([D.pewnosc; 0]);
    if W.liczbaWad > maksWad, W.wynik = "NOK"; else, W.wynik = "OK"; end
end
