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

| Zadanie                                                                | Status (zrobione / częściowo / nie) | Dowód                                                                                                                                                                                                                                   |
|------------------------------------------------------------------------|-------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Wdrożenie Certificate Pinning w warstwie sieciowej (Ktor/OkHttp)**   | Zrobione                            | Skonfigurowano natywny `<domain-config>` w `network_security_config.xml:9-18` dla domeny `supabase.co` z 4 pinami SPKI SHA-256 (aktywny łańcuch GTS WE1 + GTS Root R4 oraz zapasowe piny Let's Encrypt YR1 + ISRG Root X1).            |
| **Konfiguracja Network Security Config i walidacja komunikacji HTTPS** | Zrobione                            | Podpięto `network_security_config.xml` w `AndroidManifest.xml:42`. Flaga `cleartextTrafficPermitted="false"` blokuje ruch HTTP, `release` ufa wyłącznie certyfikatom systemowym, a `<debug-overrides>` pozwala na debugowanie z proxy. |
| **Utworzenie raportu sieciowego (Wymóg wykładu 7)**                    | Zrobione                            | Utworzono plik `docs/raport-siec.md` (oraz `docs/siec/raport-siec.md`) zawierający mapę połączeń, diagram architektury sieciowej, wszystkie 8 scenariuszy testowych, tabelę konfiguracji sieci oraz decyzje z dowodami.              |

---

## 1. Gdzie to zagrożenie występuje u nas?

| Miejsce w aplikacji                                 | Jakie dane lub funkcja są zagrożone                                                                                                                                                                                                  | Klasyfikacja danych              |
|-----------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------|
| **Ruch klient-serwer (REST API)**                   | Informacje medyczne pacjentów, wyniki diagnoz przesyłane pomiędzy aplikacją a `dvznvjuqtnspcwnqsbrl.supabase.co/rest/v1`. Podatne na ataki man-in-the-middle w publicznych sieciach Wi-Fi przy braku walidacji TLS/pinningu.          | Krytyczne / Szczególnie wrażliwe |
| **Autoryzacja (Auth API)**                          | Hasła przy logowaniu oraz wygenerowane przez serwer tokeny JWT i `refresh_token` (`auth/v1`). Ewentualny wyciek pozwala na przejęcie konta pacjenta lub lekarza.                                                                     | Krytyczne / Poufne               |
| **Strumieniowanie plików i dokumentacji (Storage)** | Zdjęcia diagnoz (np. RTG, Recepty) wędrujące z/do endpointa `/storage/v1` (oraz podglądy `AsyncImage` z użyciem `createSignedUrl`).                                                                                                   | Szczególnie wrażliwe             |
| **Osadzona mapa placówek (`WebView`)**              | Komponent `WebView` w `ClinicsMapScreen.kt:274-295` łączący się z `www.openstreetmap.org/export/embed.html` (współrzędne geograficzne przychodni, włączony JavaScript).                                                          | Niskie / Publiczne               |

---

## 2. Co już mamy?

* **Odrzucanie nieszyfrowanego ruchu (Cleartext HTTP):** W `network_security_config.xml:3` flaga `cleartextTrafficPermitted="false"` blokuje cały ruch HTTP w całej aplikacji (Ktor, Coil, WebView), przyjmując w wariancie `release` wyłącznie systemowe CA (`<certificates src="system" />`).
* **Certificate Pinning z pinami zapasowymi (Backup Pins):** W `network_security_config.xml:9-18` przypięto domenę `supabase.co` (`includeSubdomains="true"`) do kluczy publicznych **GTS WE1** i **GTS Root R4** oraz zapasowych **Let's Encrypt YR1** i **ISRG Root X1** (wygaśnięcie `2028-01-01`).
* **Bezpieczna separacja Debug vs Release i weryfikacja paczki `release`:** Sekcja `<debug-overrides>` (`network_security_config.xml:20-25`) umożliwia testowanie z proxy wyłącznie w `debug`; scalony manifest i DEX paczki `app-release-unsigned.apk` potwierdzają brak flagi `debuggable` oraz brak nieautoryzowanych SDK sieciowych.
* **Utwardzone komponenty `WebView` i całkowity brak logów w `Logcat`:** `ClinicsMapScreen.kt:286-322` i `TermsAndPrivacyScreen.kt:162-194` blokują dostęp do plików, treść mieszaną, błędy SSL (`handler?.cancel()`) oraz nawigację na obce domeny (`shouldOverrideUrlLoading`). Usunięto wszystkie wywołania `Log.e` z kodu produkcyjnego (`app/src/main`).

---

## 3. Czego brakuje?

| Luka / zagrożenie | Gdzie | Ryzyko (niskie / średnie / wysokie) | Dlaczego takie ryzyko |
| --- | --- | --- | --- |
| **Tymczasowy token `Signed URL` w parametrze zapytania przy podglądach obrazków** | `PatientRepository.kt:114`, `DoctorRepository.kt:265` | **Niskie / Średnie** | `createSignedUrl` przekazuje do komponentu `Coil` (`AsyncImage`) adres URL z parametrem `?token=...`. Choć połączenie idzie po HTTPS z pinningiem, docelowo warto przejść na autoryzowanego klienta `ImageLoader` z nagłówkiem `Bearer`. |
| **Manualny test podpisanej paczki `release` przez proxy na urządzeniu/emulatorze** | Proces odbioru QA (`app-release-unsigned.apk`) | **Niskie** | Paczka `release` została zbudowana i zweryfikowana statycznie (manifest, DEX), ale przed wdrożeniem produkcyjnym wymaga podpisania kluczem wydania i testu negatywnego z proxy MitM na urządzeniu. |

---

## 4. Jak to rozwiązuje nasza platforma?

| Mechanizm / biblioteka | Do czego go użyjemy | Pułapki i ograniczenia |
| --- | --- | --- |
| **Android Native `<domain-config>` (Network Security Config)** | Parametryzacja domeny `supabase.co` hashami SPKI SHA-256 chroniąca automatycznie wszystkie wywołania `ktor-client-android` oraz `Coil` bez ręcznego kodu walidacji TLS. | Przypięcie samego certyfikatu liścia bez pinów zapasowych (Backup Pins) zablokowałoby aplikację po jego 90-dniowej rotacji — dlatego zastosowano piny CA pośredniego i głównego. |
| **Android `<debug-overrides>`** | Zezwala wyłącznie w buildach `debug` na użycie certyfikatów użytkownika do inspekcji ruchu przez proxy (Proxyman/mitmproxy). | Wymaga testowania na wariancie `release` przed oddaniem, aby potwierdzić odrzucenie certyfikatu proxy w wersji produkcyjnej. |
| **Android `WebViewClient` (`shouldOverrideUrlLoading`, `onReceivedSslError`)** | Ograniczenie dopuszczalnych adresów ładowanych w komponencie mapy wyłącznie do `www.openstreetmap.org` (lub `file:///android_asset/` w regulaminie) i anulowanie połączeń przy błędach SSL. | Wewnętrzne linki na stronie osadzonej mapy mogą próbować otworzyć zewnętrzną witrynę w ramach tego samego okna `WebView` — stąd jawne blokowanie w `shouldOverrideUrlLoading`. |

---

## 5. Plan na kolejny tydzień (Zajęcia 8: Backend i API)

| Zadanie | Osoba | Jak udowodnimy, że działa | Pozycja w checkliście MASVS |
| --- | --- | --- | --- |
| **Audyt endpointów API i polityk RLS po stronie serwera (Z8)** | Patryk Czakon | Zestawienie pełnej listy endpointów (`/rest/v1/*`, `/storage/v1/*`) oraz weryfikacja testami, że wywołanie API z tokenem pacjenta dla cudzego `patient_id` zwraca pusty zbiór / HTTP 403. | MASVS-API-1, MASVS-AUTH |
| **Ukończenie dokumentacji** | Michał Kamiński | Uzupełnienie `docs/raport-siec.md` | MASVS-NETWORK |
