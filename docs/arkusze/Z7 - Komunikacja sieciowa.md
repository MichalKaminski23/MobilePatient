# Arkusz sekcji – „Jak to dotyczy naszej aplikacji?”

## Nagłówek

| Pole                   | Wartość                                      |
|------------------------|----------------------------------------------|
| **Sekcja / aplikacja** | MobilnyPacjent                               |
| **Technologia**        | Android (Kotlin, Jetpack Compose) + Supabase |
| **Zajęcia nr**         | 7                                            |
| **Temat zajęć**        | Komunikacja sieciowa                         |
| **Obszar MASVS**       | MASVS-NETWORK                                |
| **Osoby obecne**       | Michał Kamiński, Patryk Czakon               |

---

## 0. Status z poprzedniego tygodnia

| Zadanie                                                                | Status (zrobione / częściowo / nie) | Dowód                                                                                                                                                                                                                                                                                 |
|------------------------------------------------------------------------|-------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Wdrożenie Certificate Pinning w warstwie sieciowej (Ktor/OkHttp)**   | Zrobione                           | Zidentyfikowano potrzebę wdrożenia Pinningu i zrealizowano to za pomocą natywnego `<domain-config>` wewnątrz pliku `network_security_config.xml`. Przypięto domenę `supabase.co` głównym oraz zapasowym hashem (Backup Pin), co automatycznie i bezpiecznie obejmuje klienta.                                                               |
| **Konfiguracja Network Security Config i walidacja komunikacji HTTPS** | Zrobione                            | Stworzono konfigurację `network_security_config.xml` oraz przypięto ją w `AndroidManifest.xml` z flagą `cleartextTrafficPermitted="false"` blokującą nieszyfrowany ruch. Skonfigurowano akceptację wyłącznie certyfikatów systemowych, odrzucając te zainstalowane przez użytkownika. |
| **Utworzenie raportu sieciowego (Wymóg wykładu 7)**                    | Zrobione                            | Utworzono plik `docs/raport-siec.md` z mapą połączeń, diagramem sekwencji żądań, i zweryfikowanymi scenariuszami na podstawie wytycznych z Z7 (w szczególności brakiem konfiguracji Debug/Release) i przypisano zadania.                                                              |

---

## 1. Gdzie to zagrożenie występuje u nas?

| Miejsce w aplikacji                                 | Jakie dane lub funkcja są zagrożone                                                                                                                                                                                                  | Klasyfikacja danych              |
|-----------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------|
| **Ruch klient-serwer (REST API)**                   | Informacje medyczne pacjentów, wyniki diagnoz przesyłane pomiędzy aplikacją a `[zmienna].supabase.co/rest/v1`. Podatne na ataki man-in-the-middle na publicznych sieciach Wi-Fi (jeśli certyfikat zostałby fałszywie zaakceptowany). | Krytyczne / Szczególnie wrażliwe |
| **Autoryzacja (Auth API)**                          | Hasła w formacie jawnym i wygenerowane przez serwer tokeny JWT autoryzujące cały dostęp (Endpoint `auth/v1`). Ewentualny wyciek pozwala na przejęcie konta pacjenta / lekarza.                                                       | Krytyczne / Poufne               |
| **Strumieniowanie plików i dokumentacji (Storage)** | Zdjęcia diagnoz (np. RTG, Recepty) wędrujące z/do endpointa `/storage/v1`. Przechwycenie ruchu naruszyłoby prywatność dokumentacji medycznej.                                                                                        | Szczególnie wrażliwe             |

---

## 2. Co już mamy?

* **Odrzucanie nieszyfrowanego ruchu (Cleartext HTTP):** Posiadamy dobrze sprecyzowany
  `network_security_config.xml`, w którym główna konfiguracja odrzuca cały ruch HTTP i przyjmuje
  zaufane certyfikaty z CA dostarczane z systemem: `<certificates src="system" />`. Zablokowany jest
  ruch po IP bez poprawnych kluczy z certyfikatów.
* **Nowoczesne biblioteki u podstaw:** Korzystamy z biblioteki `io.github.jan.supabase` oraz jej
  zależności `Ktor`, które z założenia narzucają rygorystyczne sprawdzanie poprawności
  przesyłanego certyfikatu pod względem m.in. braku wygaśnięcia, zaufanej domeny i odpowiedniego
  szyfru wg bieżących standardów (np. TLS 1.2+).
* **Tokeny Auth jako Bearer, nie w adresach URL:** Aplikacja nigdy nie osadza tokenów sesyjnych jako
  parametrów adresu URL (typu `?token=XYZ`), chroniąc je tym samym przed łatwym podglądem w logach
  systemowych serwerów po drodze, ponieważ token transportowany jest hermetycznie ukryty w
  nagłówkach szyfrowanego transportu (`Authorization: Bearer`).

---

## 3. Czego brakuje?

| Luka / zagrożenie                                                              | Gdzie                                               | Ryzyko (niskie / średnie / wysokie) | Dlaczego takie ryzyko                                                                                                                                                                                                                                                                                                                |
|--------------------------------------------------------------------------------|-----------------------------------------------------|-------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Brak Certificate Pinning (Przypięcie certyfikatu w kodzie)**                 | Połączenie Ktor - Supabase API                      | **Średnie**                         | Choć ufamy certyfikatom systemowym, atakujący może przekonać użytkownika do instalacji (lub zrootować urządzenie i wstrzyknąć) swój własny certyfikat do systemowego magazynu Androida, pomyślnie oszukując aplikację (Bypass), ponieważ nasza apka nie sprawdza jawnie certyfikatu domeny docelowej, tylko weryfikuje jego ważność. |
| **Brak środowiska do deweloperskiego debugowania ruchu sieciowego (Proxying)** | Narzędzia deweloperskie i `network_security_config` | **Niskie**                          | Skonfigurowana struktura bezpieczeństwa zabrania używania aplikacji przez Proxy dla własnych, lokalnie zainstalowanych certyfikatów przez developera. Blokuje to skuteczne szukanie problemów z odpowiedziami i modyfikację paczek HTTP w celach edukacyjnych, wymuszając wyłączenie zabezpieczeń na wszystkich profilach buildów.   |

---

## 4. Jak to rozwiązuje nasza platforma?

| Mechanizm / biblioteka                        | Do czego go użyjemy                                                                                                                                                                                                                       | Pułapki i ograniczenia                                                                                                                                                                                |
|-----------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Android Native `<domain-config>` (Network Security Config)**| Użycie wbudowanego, natywnego pliku bezpieczeństwa do parametryzowania domeny `supabase.co` Hash'ami algorytmu klucza publicznego SHA-256. Automatycznie chroni każde natywne zapytanie HTTP(s) klienta. | Błędnie przemyślany i źle założony Pin bez tzw. Zapasowego Pinu (Backup Pin) po terminowym odświeżeniu certyfikatu przez operatora domeny Supabase zablokuje całą aplikację dla wszystkich pacjentów. |
| **Android `<debug-overrides>`**               | Utworzenie tagu w `network_security_config.xml`, który pozwala wyłącznie w trakcie trwania instalacji w trybie deweloperskim (odpalenie przez złącze ADB jako build Debug) akceptować niezaufane certyfikaty użytkownika proxy.           | Ułatwia rozwój i upewnia nas, że modyfikacja konfiguracji na potrzeby testu nie trafi przez przypadek (np. zapomniany komit) do profilu produkcji.                                                    |

---

## 5. Plan na kolejny tydzień (Zajęcia 8: Backend i API)

| Zadanie                                                                                     | Osoba           | Jak udowodnimy, że działa                                                                                                                                                            | Pozycja w checkliście MASVS      |
|---------------------------------------------------------------------------------------------|-----------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------|
| **Ustanowienie Certificate Pinningu z wbudowanym kluczem głównym oraz zapasem (backup)**    | Patryk Czakon   | Działający klient pomyślnie dopasowuje klucz publiczny. Próba załadowania danych przez Proxy Man'a z wstrzykniętym obcym systemowym Certyfikatem zrzuci błąd SSL.               | MASVS-NETWORK-1, MASVS-NETWORK-2 |
| **Dostosowanie Debug Overrides w ustawieniach sieci**                                       | Michał Kamiński | Dodanie odpowiedniego znacznika XML, przetestowanie pomyślnego podglądania ruchu bez zrywania certyfikatu, kompilacja na wariant Release by sprawdzić, czy dziura zniknęła z paczki. | MASVS-NETWORK-1                  |
| **Analiza widoczności danych względem pacjent / lekarz / admin z poziomu logiki i DB (Z8)** | Patryk Czakon   | Wykonanie requestów podglądu z niewłaściwej roli użytkownika wywoła błędy odmowy dostępu z rygoru Supabase.                                                                          | MASVS-API-1                      |

---