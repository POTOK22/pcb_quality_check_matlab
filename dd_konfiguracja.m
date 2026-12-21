function cfg = dd_konfiguracja()
% Wszystkie parametry eksperymentu w jednym miejscu.
% Wartosci oznaczone ZALOZENIE trzeba uzasadnic albo zastapic danymi linii.

    %% Dane
    cfg.FOLDER_OBRAZOW = 'images';        % wzgledem folderu DefectDet; '' = okno wyboru
    cfg.LICZBA_OBRAZOW = 50;              % Inf = wszystkie, 10 = szybki test
    cfg.FOLDER_WYNIKOW = 'wyniki';        % wzgledem folderu DefectDet; tu trafia kazdy przebieg

    %% Kompresja (Etap 0: PSNR, SSIM, przeplywnosc)
    cfg.JAKOSCI_JPEG = [10 20 30 40 50 60 70 80 90 95 100];
    cfg.FPS = [10 30 60];                 % przeplywnosc liczona dla tych FPS
    cfg.ZAPISZ_PRZYKLADY = true;          % kopie obrazow po kompresji do podgladu
    cfg.LICZBA_PRZYKLADOW = 2;
    cfg.JAKOSCI_PRZYKLADOW = [10 50 90];

    %% Detekcja wad (Etap 1)
    cfg.DETEKCJA = true;
    cfg.PLIK_MODELU = 'dd_model_detekcji.mat';   % z dd_trenuj_detektor
    cfg.PROG_DECYZJI = [];                % [] = prog dobrany na walidacji (w modelu)
    cfg.MAKS_WAD = 0;                     % plytka NOK, gdy wykryto wiecej wad

    %% Wplyw kompresji na detekcje i opoznienie (Etap 2, ok. 10 min)
    cfg.ETAP2 = true;
    cfg.BOOTSTRAP = 1000;                 % losowania dla 95% przedzialow ufnosci
    cfg.MARGINES_SPADKU = 0.05;           % dopuszczalny spadek mAP50 i recall
    cfg.LACZE_MBPS = [10 100 1000];
    cfg.SPRAWNOSC_PROTOKOLU = 1460/1538;  % TCP/IP w ramkach Ethernet
    cfg.OPOZNIENIE_SIECI_S = 0.001;       % ZALOZENIE: siec lokalna
    cfg.CZAS_CYKLU_S = 2;                 % ZALOZENIE: wpisz czas cyklu linii

    %% Kanal transmisyjny z ramkowaniem (dd_kanal, dziala offline)
    cfg.KANAL.WLACZ = true;               % false = sam plik, bez ramek i bledow
    cfg.KANAL.RAMKA_DANE = 1446;          % B danych; +14 B naglowka i CRC = 1460 B (MSS TCP)
    cfg.KANAL.BER = 1e-7;                 % ZALOZENIE: stopa bledow bitowych
    cfg.KANAL.P_UTRATY = 1e-3;            % ZALOZENIE: prawdopodobienstwo utraty ramki
    cfg.KANAL.ARQ = true;                 % false = jak UDP: obraz moze dojsc uszkodzony
    cfg.KANAL.MAKS_RETRANSMISJI = 10;     % limit rund ponownego wysylania

    if ~isequal(cfg.FPS, [10 30 60])
        error('Ta wersja raportu wymaga FPS = [10 30 60].');
    end
end
