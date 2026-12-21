# DefectDet – wizyjna kontrola jakości płytek PCB (MATLAB)

Projekt na przedmiot **Systemy automatyki ze sprzężeniem wizyjnym**. DefectDet to model toru wizyjnego linii kontroli jakości płytek PCB: od akwizycji obrazu, przez kompresję i transmisję w sieci, aż po detekcję wad i decyzję OK/NOK dla sterownika PLC. Głównym celem jest zbadanie, **jak kompresja obrazu i opóźnienia transmisji wpływają na skuteczność wykrywania wad** oraz na zmieszczenie się w czasie cyklu linii.

```
kamera ─► koder JPEG ─► kanał (ramki, CRC-32, ARQ) ─► dekoder ─► detektor wad ─► decyzja OK/NOK ─► PLC / HMI
```

## Wymagania

- MATLAB R2025b (testowane na 25.2)
- Image Processing Toolbox (`ssim`, `imresize`)
- Deep Learning Toolbox (detektor wad)
- Computer Vision Toolbox i Parallel Computing Toolbox **nie są wymagane** – detektor jest własną siecią w stylu YOLOX na szkielecie SqueezeNet i działa na CPU.

## Zbiór danych

Zdjęcia gołych płytek PCB z adnotacjami w formacie COCO (eksport z Roboflow), 268 obrazów i 1292 wady w pięciu klasach:

| Klasa | Wada |
|-------|------|
| MP  | brakujący otwór (missing hole) |
| OC  | przerwa w ścieżce (open circuit) |
| SC  | zwarcie (short circuit) |
| SP  | odprysk miedzi (spur) |
| SPC | nadmiarowa miedź (spurious copper) |

W repozytorium jest tylko plik adnotacji `images/defect_annotations.json`. Same zdjęcia (ok. 1,6 GB) trzeba umieścić w folderze `images/` obok tego pliku.

Podział na trening, walidację i test idzie po **projekcie płytki**, żeby ten sam wzór ścieżek nie trafił jednocześnie do treningu i testu: test to projekty 19, 48 i 100, walidacja 17 i 81 (`1_dane/dd_wczytaj_coco.m`).

## Struktura

Foldery odpowiadają blokom schematu architektury systemu.

| Folder / plik | Zawartość |
|---------------|-----------|
| `DefectDet_main.m` | główny skrypt, uruchamia cały potok |
| `dd_konfiguracja.m` | **wszystkie parametry eksperymentu** w jednym miejscu |
| `dd_sciezki.m` | dodaje foldery bloków do ścieżki MATLAB-a |
| `1_dane/` | akwizycja obrazów (`dd_akwizycja`), wczytywanie adnotacji COCO |
| `2_transmisja/` | koder i dekoder (`dd_kompresja`), kanał z ramkowaniem, CRC-32 i ARQ (`dd_kanal`), opóźnienie względem czasu cyklu (`dd_transmisja`) |
| `3_detekcja/` | sieć detekcji, trening, detekcja, IoU, decyzja OK/NOK |
| `4_analiza/` | PSNR, SSIM, przepływność, ocena detekcji (mAP50, recall), Etap 2 |
| `5_raport/` | wykresy, pliki CSV i arkusz XLSX z wynikami |
| `dd_model_detekcji.mat` | wytrenowany model detektora |
| `dd_test_kanalu.m` | szybki test kanału transmisyjnego (bez obrazów i modelu) |
| `dd_test_zgodnosci.m` | test regresji: porównanie CSV z dwóch przebiegów |
| `docs/` | przykładowe wykresy do tego pliku |

## Uruchomienie

W MATLAB-ie ustaw folder repozytorium jako bieżący, a potem:

```matlab
DefectDet_main          % cały potok: kompresja, detekcja (Etap 1) i Etap 2
dd_test_kanalu          % kilka sekund, sprawdza ramkowanie, CRC i ARQ
dd_test_zgodnosci       % porównuje dwa ostatnie foldery wyników
```

Ponowny trening detektora (ok. 1 h na CPU, nadpisuje `dd_model_detekcji.mat`):

```matlab
dd_sciezki; dd_trenuj_detektor('images')
```

Każdy przebieg zapisuje się w nowym podfolderze `wyniki/DefectDet_wyniki_RRRRMMDD_GGMMSS/` (wykresy PNG, pliki CSV, `DefectDet_wyniki.xlsx`, `README_wyniki.txt`). Nazwę folderu `wyniki` można zmienić w `dd_konfiguracja.m` (`cfg.FOLDER_WYNIKOW`). Folder `wyniki/` nie jest wersjonowany.

## Etapy badania

1. **Etap 0 – jakość po kompresji.** Dla JPEG Q = 10…100 liczone są rozmiar, PSNR, SSIM, PSNR w obszarach wad (ROI z COCO) i przepływność przy 10, 30 i 60 FPS.
2. **Etap 1 – detekcja wad.** Ocena detektora na zbiorze testowym: AP50 dla każdej klasy, mAP50, precision, recall i F1.
3. **Etap 2 – wpływ kompresji i kanału na detekcję.** Każdy obraz testowy przechodzi przez koder, kanał z błędami bitowymi i utratą ramek, dekoder i detektor. Wynik to mAP50 i recall w funkcji Q z 95% przedziałami ufności (bootstrap) oraz minimalna jakość JPEG, przy której spadek nie przekracza zadanego marginesu. Dodatkowo liczone jest opóźnienie inspekcji względem czasu cyklu dla łączy 10, 100 i 1000 Mb/s.

### Kanał transmisyjny

`dd_kanal` dzieli plik na ramki: nagłówek 10 B (synchronizacja `0xA5 0x5A`, flagi, id obrazu, numer ramki, długość), do 1446 B danych i CRC-32. Cała ramka ma 1460 B, czyli mieści się w jednym segmencie TCP. Kanał wprowadza błędy bitowe (BER) i gubi ramki, odbiornik odrzuca ramki z błędnym CRC, a ARQ z powtarzaniem wybiórczym dosyła brakujące. Bez ARQ kanał zachowuje się jak UDP i obraz może dojść niekompletny.

## Wyniki (przebieg z 21.12.2026, 48 zdjęć testowych)

Detekcja na obrazach oryginalnych (próg decyzji 0,53):

| Klasa | AP50 | Precision | Recall |
|-------|------|-----------|--------|
| MP  | 0,949 | 0,969 | 0,886 |
| OC  | 0,949 | 1,000 | 0,792 |
| SC  | 0,743 | 0,844 | 0,574 |
| SP  | 0,891 | 0,833 | 0,714 |
| SPC | 0,880 | 0,969 | 0,660 |
| **Razem** | **0,883** | **0,920** | **0,717** |

Wpływ kompresji JPEG na detekcję:

| Wariant | mAP50 | Recall | Średni rozmiar | Spełnia margines 5 p.p. |
|---------|-------|--------|----------------|--------------------------|
| PNG (oryginał) | 0,883 | 0,717 | ok. 5,9 MiB | – |
| JPEG Q = 40 | 0,886 | 0,735 | ok. 169 KiB | tak |
| JPEG Q = 30 | 0,880 | 0,712 | ok. 140 KiB | tak |
| JPEG Q = 20 | 0,858 | 0,655 | ok. 112 KiB | nie |
| JPEG Q = 10 | 0,621 | 0,230 | ok. 88 KiB | nie |

**Wniosek:** JPEG Q = 30 to najniższa jakość, przy której detekcja nie traci więcej niż 5 punktów procentowych mAP50 i recall, a obraz jest ok. 40 razy mniejszy od PNG. Przy Q = 30 całkowite opóźnienie (95. percentyl) wynosi ok. 0,82 s na łączu 10 Mb/s i ok. 0,66 s na 1 Gb/s, co daje ponad 1 s zapasu przy założonym czasie cyklu 2 s.

![PSNR w funkcji jakości JPEG](docs/02_PSNR_JPEG.png)
![Detekcja w funkcji jakości JPEG](docs/10_detekcja_JPEG.png)
![Opóźnienie inspekcji](docs/11_opoznienie.png)

## Założenia

Parametry oznaczone w `dd_konfiguracja.m` jako ZAŁOŻENIE nie pochodzą z rzeczywistej linii i trzeba je uzasadnić albo zastąpić danymi: czas cyklu 2 s, opóźnienie sieci 1 ms, BER 1e-7 i prawdopodobieństwo utraty ramki 1e-3. Zbiór zawiera wyłącznie płytki z wadami (brak płytek OK), więc odsetek fałszywych alarmów na dobrych płytkach nie jest tu mierzony.
