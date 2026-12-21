function decyzja = dd_decyzja(detekcje, progPewnosci, maksWad)
% Decyzja o plytce na podstawie detekcji: OK albo NOK.
% detekcje: tabela z dd_detekcja, progPewnosci: minimalna pewnosc,
% maksWad: ile wad dopuszczamy (0)
% decyzja: struktura wynik ("OK"/"NOK"), liczbaWad, klasy, maksPewnosc
    if nargin < 3, maksWad = 0; end
    detekcje = detekcje(detekcje.pewnosc >= progPewnosci, :);
    decyzja.liczbaWad = height(detekcje);
    decyzja.klasy = strjoin(unique(detekcje.klasa), '+');
    if height(detekcje) == 0, decyzja.klasy = ""; end
    decyzja.maksPewnosc = max([detekcje.pewnosc; 0]);
    if decyzja.liczbaWad > maksWad, decyzja.wynik = "NOK"; else, decyzja.wynik = "OK"; end
end
