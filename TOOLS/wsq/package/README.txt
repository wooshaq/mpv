mpv WsQ 0.42.0-WsQ.49 (build b20261222)
======================================
Własny build mpv 0.42.0 (Windows x64) zbudowany ze źródeł.

Co jest zmienione względem oficjalnego mpv
- Twój zmodyfikowany uosc (5.10.0: zawijany tytuł, rozdziały "skip" jako intros)
  jest wkompilowany w mpv.exe i ładuje się sam jako główny OSC.
  Stary osc i osd-bar są domyślnie wyłączone.
  Folder "uosc" obok mpv.exe trzyma tylko dane: tłumaczenia (intl), char-conv
  i bin\ziggy-windows.exe (pomocnik uosc: schowek, napisy online).
  Jeśli masz własny uosc w %APPDATA%\mpv\scripts, wbudowany się nie ładuje (wygrywa Twój).
  Wyłączenie: load-uosc=no w mpv.conf.
- Okno pamięta położenie i wielkość (plik %APPDATA%\mpv\wsq-window.txt).
  Zapisywany jest zawsze ostatni stan OKIENKOWY, więc po zamknięciu na
  pełnym ekranie (albo zmaksymalizowanym) mpv startuje znowu w oknie, małe,
  tam gdzie było. Wyłączenie: remember-window=no. Pomijane, gdy sam podasz
  --geometry lub --autofit.
- auto-window-resize=no domyślnie: kolejny plik nie zmienia wielkości okna.
- Tagi na linii czasu (chapters 2.0), niezależne od rozdziałów:
  * Klawisz t = siatka samych piktogramów (bez podpisów). Klik albo klawisz 1-9 dodaje tag
    w obecnym momencie, nazwa pokazuje się tylko po najechaniu. Pod siatką trzy ikony:
    usuń najbliższy tag (±3 s), lista tagów w pliku (klik = skok), zapisz tagi do MKV.
    Esc / t / prawy przycisk zamyka. Wielkość ikon: picker_size w wsq-tags-style.conf.
    Stare menu z listą: tags_picker=list w script-opts\uosc.conf.
  * Lista: %APPDATA%\mpv\wsq-tags.conf, jedna linia = jedna pozycja w menu:
      nazwa wyświetlana = nazwa użytkowa = plik ikony [= grupa]
    nazwa wyświetlana: w menu i po najechaniu; nazwa użytkowa: zapisywana w tagu;
    plik ikony: z %APPDATA%\mpv\wsq-tags\ (albo pełna ścieżka). Ta sama nazwa może mieć
    kilka ikon. Stary zapis "nazwa=001" też działa (001.png / [001].png).
    Zmiany w conf/PNG łapie przy następnym otwarciu menu.
  * Rozwinięta linia czasu: piktogramy w miejscu tagów, najechanie pokazuje pełną nazwę,
    klik przewija, nad i pod piktogramem cienka kreska. Jeśli piktogram wypada pod czasem
    z lewej/prawej, ten czas idzie nad pasek w pigułce. Kolejność od dołu: pasek >
    czas (lewy/prawy) > czas pod kursorem > nazwa tagu.
  * Nakładające się piktogramy: nic nie jest przesuwane. Pojedynczy tag zawsze stoi dokładnie
    w swoim czasie (pełna ikona). Kilka tagów tej samej grupy blisko siebie to "seria":
    - seria = sama liczba tagów w białym kółku na środku paska; tylko seria grupy wymienionej
      jako pierwsza w linii "! priorytet" pokazuje zamiast liczby mniejszą ikonę
      (mini_icon_scale, domyślnie 0.6),
    - kreseczki na górze i na dole paska pokazują prawdziwe miejsca tagów serii.
    Podział na ikony i serie: w każdym odcinku między ikonami o ważności 1 player wybiera
    układ z jak najmniejszą liczbą serii, w którym nic się nie nakłada (także na ikony
    o ważności 1), a podziały wypadają w największych przerwach - bliskie tagi zostają razem.
    Szerokość ikony do tych obliczeń: pełny rozwinięty pasek x group_distance
    (wsq-tags-style.conf, domyślnie 1; mniej = mniej łączenia; 0 = bez łączenia).
    icon_overlap (domyślnie 0.35): jaka część szerokości ikony może być zasłonięta przez
    sąsiada - ikony mają zwykle przezroczyste marginesy; więcej = mniej łączenia.
    Ikony o ważności 1 mogą być zasłonięte najwyżej w 10 %.
    Tagi grupy o ważności 1 (= 1 w 4. polu albo pierwszej w "! priorytet") są granicami: seria innych tagów nigdy
    nie przechodzi przez taką ikonę - jedna seria jest przed nią, następna za nią.
    Ikona o ważności 1 ma zawsze pełny rozmiar i stoi dokładnie w swoim czasie. Tagi, które by na
    nią wpadały, doczepiają się do niej jako mała plakietka "+N" w prawym górnym rogu ikony; kilka
    ikon o ważności 1 blisko siebie to jedna ikona z "+N". Najechanie na ikonę pokazuje jej nazwę
    i czas oraz lupę ze wszystkimi doczepionymi tagami.
    Lupa stoi zawsze tuż nad paskiem; czas z boku uniesiony nad pasek przeskakuje wtedy nad lupę.
    Liczba, która wypadłaby na ikonie innej grupy, staje tuż obok niej.
    Typy grup: opcjonalne 4. pole w wsq-tags.conf (nazwa = użytkowa = ikona = grupa). Łączą się
    tylko ikony tej samej grupy (bez pola = wspólna grupa).
    Ważność: liczba w 4. polu (np. "Plemniki = plemniki = [009].png = 1") - 1 = najważniejsza,
    tagi bez grupy są najmniej ważne. Albo linia "! priorytet = grupa1, grupa2" w wsq-tags.conf
    (pierwsza najważniejsza) dla grup nazwanych słowami.
    Klik w pasek przewija dokładnie w miejsce kursora. Pojedyncza ikona: górna połowa działa
    jak pasek (czas pod kursorem), dolna połowa przewija dokładnie do tagu.
    Najechanie na mniejszą ikonę albo liczbę otwiera tuż nad paskiem lupę: powiększony wycinek
    osi czasu (czas początku i końca w rogach), w którym ikony stoją w swoich prawdziwych
    miejscach. Najechanie ikony w lupie = nazwa i czas, a na pasku podświetla się jej miejsce;
    klik = skok.
  * Zwinięty pasek: cienka biała kreska nad paskiem w miejscu tagu.
  * Zapis: plik obok filmu "film.mkv.wsqtags" (linie HH:MM:SS.mmm=nazwa_użytkowa|plik_ikony).
    Do MKV bez remuxu: menu > "Zapisz tagi do MKV" (mkvpropedit, globalny tag WSQ_TAGS;
    inne tagi zostają). MKVToolNix musi być w PATH albo ustaw w script-opts\uosc.conf:
    tags_mkvtoolnix=C:\Program Files\MKVToolNix
    (bez tej linii player sam szuka w Program Files, Program Files (x86), %LOCALAPPDATA%\Programs
    i w folderze MKVToolNix obok mpv-wsq.exe)
    Ręcznie: mkvpropedit film.mkv --tags global:tagi.xml
    Plik obok filmu ma pierwszeństwo przed tagiem w MKV.
  * Rozmiary: %APPDATA%\mpv\wsq-tags-style.conf. Rozwinięta linia czasu rośnie z oknem
    (timeline_auto_pct = % wysokości okna, timeline_auto_min/max w px; 0 = stała z uosc.conf;
    timeline_tags_min = minimum w px, gdy film ma tagi, do 400),
    plus mnożniki icon_scale, mini_icon_scale, time_scale, hover_time_scale, name_scale. Wzór w folderze "przyklad".
  * Ustawienia w script-opts\uosc.conf: tags_config, tags_icons, tags_mkvtoolnix, tags_overlay_id.
  * Przykład: folder "przyklad" (conf, 2 piktogramy, plik tagów).
- Głośność (kółko myszy, 9/0, / *, klawisze multimedialne) i wyciszenie (m) bez napisu
  "Volume: xx%" - zamiast niego na chwilę pokazuje się wskaźnik głośności uosc po prawej.
  Własne skróty w input.conf mają pierwszeństwo; żeby zrobić tak samo u siebie:
  WHEEL_UP no-osd add volume 2; script-binding uosc/flash-volume
- Przycisk scen przed filtrem tagów (element "wsq-scenes" w controls=): klik otwiera obok niego
  przyciemniony panel (jak lupa) z ikoną każdego rodzaju tagu z filmu i liczbą scen w plakietce.
  Klik w ikonę = najbliższa scena tego rodzaju za bieżącym miejscem filmu (po ostatniej znów
  pierwsza). Podpowiedź pokazuje scenę, w której jest teraz film: "2/5" = druga na osi czasu,
  "–/5" = jeszcze przed pierwszą. Panel zostaje otwarty. Rodzaje o ważności 1 na końcu. Ponowny klik w przycisk zamyka panel.
  Pasek przycisków podnosi się nad czas uniesiony nad pasek.
- Menu tagów (t): przycisk "+" = nowa sekcja: pyta o nazwę główną i nazwę pliku ikony
  (proponuje np. pocalunek.png), dopisuje do wsq-tags.conf "Nazwa = pocalunek = pocalunek.png"
  i od razu stawia taki tag w bieżącym miejscu. Jeśli pliku ikony nie ma, tworzy go w folderze
  ikon jako kopię tymczasowej ikony robót drogowych (uosc\wsq-placeholder.png) - wystarczy
  potem nadpisać ten plik właściwą ikoną. Tag bez pliku ikony też pokazuje tymczasową ikonę.
- Menu tagów (t): przycisk "Wyciągnij tagi z MKV do pliku obok filmu" (poprzedni plik .wsqtags
  zostaje jako .wsqtags.bak).
- Przycisk filtra tagów na dolnym pasku (zamiast pętli playlisty; przycisku pełnego ekranu nie ma):
  wszystkie tagi -> tylko ważność 1-2 -> tylko ważność 1. Stan zapamiętany w
  %APPDATA%\mpv\wsq-tags-filter.txt. Jeśli masz w script-opts\uosc.conf własną linię
  controls=..., wpisz tam "wsq-tags" w miejsce "loop-playlist" i usuń ",gap,fullscreen"
  z końca (albo usuń całą linię controls=, żeby użyć ustawienia wbudowanego).
- Okładka z pliku (załącznik MKV: cover.jpg / cover.png / cover_land.jpg / small_cover.jpg,
  pierwszeństwo ma cover.*) w lewym górnym rogu przed tytułem, wysoka na tytuł + rozdział.
  Wyłączenie: cover_mkv=no, wielkość: cover_scale=1.5 (domyślnie; 1 = tytuł + rozdział) w script-opts/uosc.conf.
  Okładkę do MKV dodasz bez remuksu: mkvpropedit film.mkv --attachment-name cover.jpg
  --attachment-mime-type image/jpeg --add-attachment okladka.jpg
- Obsada po lewej stronie okna, pod tytułem i rozdziałem: kolumna okrągłych portretów z wiekiem
  w dniu premiery w czarnej plakietce na rogu. Najechanie = nazwisko i obecny wiek; górny
  pasek nie przygasa, póki kursor jest nad okładką albo portretami.
  Gdy się nie mieszczą w wysokości okna, reszta jako kółko "+N".
  Klik na portret = lista całej obsady (wiek, data urodzenia, "Pobierz ponownie z R18").
  * Najpierw dane z Video Hub App WsQ (tylko odczyt): hub z settings.json, aktorki = tagi z grupy
    "Grupa osób (profile)", data urodzenia i zdjęcie z wsq-online\people.json (Twoje ręczne
    poprawki mają pierwszeństwo), data premiery z wsq-online\r18-cache.json. Wiek liczony jak w VHA.
  * Filmu nie ma w VHA albo brak tam aktorek: pobiera z R18.dev (obsada, zdjęcie, data premiery)
    i javdatabase.com (data urodzenia, jak VHA) przez curl.exe z Windows i zapisuje w
    %APPDATA%\mpv\cache\wsq-cast (kilkaset bajtów + zdjęcie ok. 5 KB na aktorkę).
    Nieznane kody pyta ponownie po tygodniu.
  * Kod filmu: gdy tytuł w MKV ma inny kod niż nazwa pliku (np. plik "BBI-099…", w środku MEYD-719),
    wygrywa tytuł z MKV – tak jak okładka i tytuł na górze. Wtedy wpis VHA tego pliku (tagi
    dopasowane po nazwie) jest pomijany, obsada idzie po kodzie z tytułu. W liście obsady widać
    "Kod z tytułu MKV" i kod z nazwy pliku.
  * Ta sama osoba otagowana kilka razy pokazuje się raz: alias z biblioteki tagów VHA, inna
    latynizacja (Goto / Gotou / Gotoh, ō/ū), odwrotna kolejność imienia i nazwiska, wielkość liter,
    to samo ID z R18, to samo kanji, ten sam adres albo plik zdjęcia.
    Z połączonych wpisów brane jest najlepsze zdjęcie (najpierw Twoje własne z VHA, potem
    jakiekolwiek istniejące) i data urodzenia, jeśli pierwszy wpis jej nie miał.
  * Zdjęcia (też własne z VHA), ikony tagów i okładki: PNG, JPEG, WebP oraz każdy inny format,
    który czyta ffmpeg – AVIF, GIF, BMP, TIFF, JPEG XL itd.
  * script-opts\uosc.conf: vha_cast, vha_settings (folder ustawień VHA, domyślnie
    %APPDATA%\video-hub-app-2), vha_hub, cast_online, cast_cache, cast_overlay_id.
- Bez samoaktualizacji uosc: usunięta pozycja menu "Update uosc", sprawdzanie wersji na GitHubie
  i wywołanie instalatora uosc przez PowerShell ("irm ... | iex") – nadpisałoby Twój uosc wersją
  oryginalną, a sam wzorzec "pobierz skrypt i uruchom" drażnił antywirusy.
- Folder fonts: ikony uosc (używane tylko, gdy nie masz %APPDATA%\mpv\fonts).
- Uwaga: jeśli w mpv.conf masz fs=yes, mpv dalej będzie startował na pełnym ekranie.

Instalacja: rozpakuj folder mpv-WsQ gdziekolwiek i uruchom mpv-wsq.exe.
Program nazywa się mpv-wsq.exe (opis w pliku: "mpv WsQ"), żeby Windows nie mylił go z oryginalnym mpv.exe.
Skojarzenia plików: uruchom zarejestruj-mpv-wsq.bat (bez admina, tylko dla Twojego konta) -
mpv WsQ pojawi się w "Otwórz za pomocą" i otworzą się Aplikacje domyślne, gdzie ustawiasz go dla rozszerzeń.
Po przeniesieniu folderu uruchom skrypt ponownie. Usunięcie: wyrejestruj-mpv-wsq.bat.
Twoja konfiguracja z %APPDATA%\mpv działa jak dotąd.

Źródła: https://github.com/wooshaq/mpv (gałąź wsq). Ta paczka powstała w GitHub Actions – log kompilacji
i sumy SHA-256 są przy wydaniu na GitHubie.
