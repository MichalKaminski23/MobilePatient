# Raport: komunikacja sieciowa — MobilnyPacjent

## 1.1 Mapa połączeń

```mermaid
graph TD
    A[Aplikacja MobilePatient] -->|HTTPS POST /auth/v1| B(Supabase Auth API)
    A -->|HTTPS GET/POST/PATCH/DELETE /rest/v1| C(Supabase PostgREST API)
    A -->|HTTPS GET/POST/DELETE /storage/v1| D(Supabase Storage API)
    A -->|HTTPS GET via Coil AsyncImage| D
    A -->|HTTPS GET via WebView| E(OpenStreetMap Embed)

    subgraph Backend Supabase - dvznvjuqtnspcwnqsbrl.supabase.co
        B
        C
        D
    end

    subgraph Zewnętrzne WebView
        E[www.openstreetmap.org]
    end
```

| Połączenie | Domena | Co wysyłamy | Protokół | Uwierzytelnienie | Problem | Decyzja i źródło |
| --- | --- | --- | --- | --- | --- | --- |
| **Supabase Auth (Logowanie / sesja)** | `dvznvjuqtnspcwnqsbrl.supabase.co/auth/v1` | E-mail, hasło (przy logowaniu/zmianie hasła), `refresh_token`, JWT przy wylogowaniu i weryfikacji sesji | HTTPS (TLS 1.2+) przez Ktor (`ktor-client-android`) | Nagłówek `apikey` oraz `Authorization: Bearer <JWT>` (`AuthRepository.kt`) | W buildzie bez pinningu atakujący z zaufanym certyfikatem CA mógłby przechwycić hasło lub token odświeżania | Wdrożono wymóg HTTPS (`cleartextTrafficPermitted="false"`) i Certificate Pinning dla `supabase.co` (`network_security_config.xml:3-18`). Zgodność z MASVS-NETWORK-1, MASVS-NETWORK-2. |
| **Supabase REST (Dane medyczne i audyt)** | `dvznvjuqtnspcwnqsbrl.supabase.co/rest/v1` | Dane profilowe (imię, nazwisko, PESEL), wpisy medyczne, e-recepty, wizyty, wpisy `audit_logs` | HTTPS (TLS 1.2+) przez Ktor (`Postgrest`) | Nagłówek `apikey` + `Authorization: Bearer <JWT>` (w nagłówku, nigdy w URL) | Przechwycenie ruchu na publicznym Wi-Fi lub zrootowanym urządzeniu ujawniłoby dane medyczne szczególnej kategorii | Natywny Certificate Pinning (piny aktywne i zapasowe) w `network_security_config.xml:9-18` oraz ignorowanie certyfikatów użytkownika w `release`. |
| **Supabase Storage (Skany i dokumenty)** | `dvznvjuqtnspcwnqsbrl.supabase.co/storage/v1` | Pliki binarne badań (obrazy, PDF), ścieżki `patientId/...` | HTTPS (TLS 1.2+) przez Ktor (`Storage`) oraz `Coil` (`AsyncImage`) | `Authorization: Bearer <JWT>` dla `upload`/`downloadAuthenticated` (`DoctorRepository.kt:360`); podpisany token `?token=` w URL dla `createSignedUrl` (`PatientRepository.kt:114`) | Wywołanie `createSignedUrl` umieszcza tymczasowy token dostępu w parametrze URL przekazywanym do Coil (`AsyncImage`) | Dokumenty wrażliwe pobierane są autoryzowanym żądaniem `downloadAuthenticated` (nagłówek `Bearer`), a dla podglądów `AsyncImage` zaplanowano przejście z `Signed URL` na autoryzowany `ImageLoader`. Ruch chroniony przez `pin-set`. |
| **Mapa klinik (WebView)** | `www.openstreetmap.org/export/embed.html` | Współrzędne geograficzne placówki (`lat`, `lng`, `bbox`) w parametrach URL | HTTPS (`WebView` w `ClinicsMapScreen.kt:274-325`) | Brak (publiczny widok mapy, bez tokenów użytkownika) | Domyślny `WebViewClient` pozwalałby nawigować poza `openstreetmap.org`, a domyślne ustawienia nie wyłączały dostępu do plików | Zablokowano dostęp do plików/contentu (`allowFileAccess = false`, `allowContentAccess = false`), wyłączono `mixedContent` i geolokację, ograniczono nawigację w `shouldOverrideUrlLoading` wyłącznie do `https://www.openstreetmap.org` i dodano `handler?.cancel()` w `onReceivedSslError` (`ClinicsMapScreen.kt:286-322`). |
| **Regulamin i RODO (WebView lokalny)** | Brak sieci (`file:///android_asset/`) | Brak danych sieciowych | Lokalny odczyt `assets/legal/regulamin_rodo.html` (`TermsAndPrivacyScreen.kt:158-200`) | Brak | Możliwość przejścia do zewnętrznego linku w oknie dokumentu | Zablokowano dostęp do systemu plików (`allowFileAccess = false`, `allowContentAccess = false`), wymuszono wyłącznie schemat `file:///android_asset/` w `shouldOverrideUrlLoading` i odrzucanie błędów SSL (`TermsAndPrivacyScreen.kt:162-194`). |
| **Analityka, raporty awarii, inne SDK** | Brak (brak Firebase Analytics/Crashlytics, brak SDK reklamowych; `play-services-maps` nie jest dodane w `app/build.gradle.kts`) | Brak danych wysyłanych do podmiotów trzecich | Brak | Brak | Ryzyko przypadkowego dodania bibliotek telemetrycznych w bibliotekach pośrednich | Analiza pliku DEX zbudowanego wariantu `release` (`app-release-unsigned.apk`) potwierdziła wyłącznie endpointy `dvznvjuqtnspcwnqsbrl.supabase.co` oraz `www.openstreetmap.org` — brak SDK śledzących. |

---

## 1.2 Scenariusze

| Scenariusz | Co powinno się stać | Co dzieje się u nas | Jak sprawdziliśmy |
| --- | --- | --- | --- |
| **Publiczne Wi-Fi z podsłuchem** | Cała komunikacja jest szyfrowana (TLS), a próby downgrade'u do `http://` lub podstawienia fałszywego certyfikatu są odrzucane. | Flaga `cleartextTrafficPermitted="false"` (`network_security_config.xml:3`) blokuje nieszyfrowany ruch, a `<pin-set>` weryfikuje klucz publiczny serwera. | Inspekcja zbudowanego manifestu `release` (`processReleaseMainManifest/AndroidManifest.xml`), `network_security_config.xml` oraz weryfikacja łańcucha certyfikatów serwera Supabase. |
| **Proxy z własnym certyfikatem CA (np. Proxyman / Burp)** | W wariancie `release` aplikacja odrzuca certyfikat wystawiony przez proxy; w `debug` deweloper może badać ruch. | W `release` połączenie jest blokowane zarówno przez brak zaufania dla `user` CA, jak i przez weryfikację `<pin-set>` dla `supabase.co`. W `debug` działa sekcja `<debug-overrides>` (`network_security_config.xml:20-25`). | Zbudowano paczkę `release` (`:app:assembleRelease`) i zweryfikowano brak flagi `debuggable` w manifeście `release` oraz poprawność obu łańcuchów CA na żywym serwerze. |
| **Certyfikat dodany przez użytkownika** | Aplikacja w wersji produkcyjnej (`release`) ufa wyłącznie systemowym CA (`system`) i ignoruje certyfikaty dodane przez użytkownika (`user`). | `<base-config>` zawiera wyłącznie `<certificates src="system" />` (`network_security_config.xml:4-6`). Certyfikaty użytkownika są aktywne wyłącznie w `<debug-overrides>`. | Weryfikacja `network_security_config.xml:3-7` i `20-25` oraz scalonego manifestu `release`. |
| **Zapytanie przez `http://`** | System i klient HTTP odrzucają wszelkie połączenia nieszyfrowane (`http://`). | `cleartextTrafficPermitted="false"` blokuje ruch po porcie 80 w całej aplikacji (Ktor, Coil i WebView); `WebView` ma dodatkowo `MIXED_CONTENT_NEVER_ALLOW`. | Skanowanie plików DEX w `app-release-unsigned.apk` i przegląd `app/src/main` – brak adresów `http://` aplikacji. |
| **Serwer wymienia certyfikat** | Aplikacja musi nadal działać płynnie podczas okresowej rotacji certyfikatu serwera. | Zamiast 90-dniowego certyfikatu liścia przypięto certyfikaty pośrednie i główne (**GTS WE1**, **GTS Root R4**) oraz **2 piny zapasowe** (**Let's Encrypt YR1**, **ISRG Root X1**) w `network_security_config.xml:11-17`. | Weryfikacja łańcucha TLS dla `supabase.co` oraz `dvznvjuqtnspcwnqsbrl.supabase.co` – potwierdzono zgodność obu ścieżek CA. |
| **Token lub dane w adresie URL** | Tokeny sesyjne (JWT) nigdy nie trafiają do parametrów URL, lecz wyłącznie do nagłówka `Authorization: Bearer`. | Zapytania Auth i PostgREST wysyłają JWT w nagłówkach. Wyjątkiem są tymczasowe linki `createSignedUrl` w `PatientRepository.kt:114` / `DoctorRepository.kt:265` (parametr `?token=` dla `Coil`). | Przeszukanie kodu `app/src/main` (`AuthRepository.kt`, `PatientRepository.kt:114`, `DoctorRepository.kt:262-265,360`). |
| **Przekierowanie na obcą domenę** | Aplikacja i `WebView` nie powinny podążać bez kontroli za przekierowaniami na niezaufane domeny. | Ktor w `SupabaseProvider.kt` łączy się wyłącznie ze stałym hostem `BuildConfig.SUPABASE_URL`. W `ClinicsMapScreen.kt:301-312` i `TermsAndPrivacyScreen.kt:181-186` dodano `shouldOverrideUrlLoading` blokujące obce domeny. | Przegląd kodu `ClinicsMapScreen.kt:301-320` i `TermsAndPrivacyScreen.kt:181-194`. |
| **Ruch z SDK i WebView** | Żadne SDK nie wysyła danych medycznych ani identyfikatorów pacjenta na zewnątrz; WebView jest odizolowane od sesji aplikacji. | Brak SDK analitycznych/reklamowych w `app/build.gradle.kts`. `WebView` w `ClinicsMapScreen.kt` nie ma dostępu do tokenów sesyjnych Supabase, plików lokalnych ani geolokacji i wysyła wyłącznie współrzędne wybranej przychodni. | Inspekcja plików DEX w `app-release-unsigned.apk`, `app/build.gradle.kts` oraz `ClinicsMapScreen.kt:274-322`. |

---

## 1.3 Konfiguracja sieci

| Ustawienie | U nas teraz (plik:linia) | Docelowo | Uzasadnienie i źródło |
| --- | --- | --- | --- |
| **Ruch bez szyfrowania (`http`)** | Zablokowany globalnie (`network_security_config.xml:3`: `cleartextTrafficPermitted="false"`) | Pozostaje zablokowany globalnie | Wymóg OWASP MASVS-NETWORK-1; ochrona przed podsłuchem i modyfikacją ruchu na poziomie sieci. |
| **Zaufane urzędy certyfikacji** | Wyłącznie certyfikaty systemowe (`network_security_config.xml:5`: `<certificates src="system" />`) | Pozostaje bez zmian (systemowe w `release`) | Zgodność z Android Network Security Config (API 28+). |
| **Certyfikaty dodane przez użytkownika** | Ignorowane w `release`, dozwolone wyłącznie w `debug` przez `<debug-overrides>` (`network_security_config.xml:20-25`) | Bez zmian | Umożliwia testowanie przez proxy w środowisku deweloperskim bez osłabiania buildu produkcyjnego (`release`). |
| **Pinning — czy i dla których domen** | Włączony dla `supabase.co` (`includeSubdomains="true"`, `network_security_config.xml:9-18`) | Pozostaje włączony dla `supabase.co`; brak pinningu dla publicznej mapy OSM | Ochrona kluczowego API z danymi medycznymi (MASVS-NETWORK-2) przed atakiem MitM z użyciem podrobionego lub skompromitowanego CA. |
| **Zapasowy pin i plan wymiany** | Wdrożone 4 piny SHA-256 (`network_security_config.xml:11-17`, wygaśnięcie `2028-01-01`): GTS WE1 (`kIdp6NNEd8...`), GTS Root R4 (`mEflZT5eno...`) oraz zapasowe Let's Encrypt YR1 (`LoMHBottti...`) i ISRG Root X1 (`C5+lpZ7tcV...`) | Bez zmian; coroczny przegląd pinów przed datą `expiration` | Przypinanie do CA pośredniego/głównego oraz zachowanie zapasowej ścieżki Let's Encrypt zapobiega blokadzie aplikacji przy automatycznej rotacji certyfikatu co 90 dni (Wykład 7, slajd 10). |
| **Różnice między `debug` a `release`** | Wydzielona sekcja `<debug-overrides>` (`network_security_config.xml:20-25`), manifest `release` bez flagi `debuggable` | Pozostaje bez zmian; opcjonalny test manualny z proxy na podpisanym `release` | Gwarancja, że ułatwienia debugowe nie przedostają się do wersji produkcyjnej. |
| **Logowanie ruchu sieciowego** | Brak pluginu logującego treść zapytań/nagłówków HTTP w Ktor (`SupabaseProvider.kt`); usunięto również wszelkie wywołania `Log.e(...)` do `Logcat` w całym kodzie aplikacji | Pozostaje bez zmian (zero logowania ruchu sieciowego i wyjątków do `Logcat`) | Całkowicie eliminuje ryzyko wycieku wrażliwych metadanych, ścieżek pacjentów (`storage_path`) lub tokenów przez systemowy `Logcat` (OWASP MASTG-STORAGE / MASVS-NETWORK). |

---

## 1.4 Decyzje

1. **Natywny Certificate Pinning dla `supabase.co` z zapasem kluczy (Backup Pins)**: Zastosowano wbudowany mechanizm Android `NetworkSecurityConfig` (`<domain-config>`) zamiast niestandardowego walidatora w kodzie. Przypięto klucze publiczne (SPKI SHA-256) aktualnej ścieżki projektowej **Google Trust Services (WE1, GTS Root R4)** oraz zapasowej **Let's Encrypt (YR1, ISRG Root X1)** z datą wygaśnięcia `2028-01-01`.
   * *Dowód/Źródło*: [`network_security_config.xml`](file:///C:/Users/Michal/MobilePatient/app/src/main/res/xml/network_security_config.xml#L9-L18) linie 9–18, podpięte w [`AndroidManifest.xml`](file:///C:/Users/Michal/MobilePatient/app/src/main/AndroidManifest.xml#L42) linia 42. OWASP MASVS-NETWORK-2 oraz Wykład 7 (slajd 10).
2. **Globalna blokada ruchu nieszyfrowanego (`http://`) i separacja trybu `debug`/`release`**: Wymuszono `cleartextTrafficPermitted="false"` oraz akceptację wyłącznie certyfikatów systemowych w bazowej konfiguracji, wydzielając akceptację certyfikatów użytkownika do sekcji `<debug-overrides>` oraz weryfikując paczkę `app-release-unsigned.apk` (brak `debuggable`, brak obcych SDK w plikach DEX).
   * *Dowód/Źródło*: [`network_security_config.xml`](file:///C:/Users/Michal/MobilePatient/app/src/main/res/xml/network_security_config.xml#L3-L25) linie 3–7 i 20–25; manifest wynikowy `app/build/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml`. OWASP MASVS-NETWORK-1 oraz Wykład 7 (slajd 7).
3. **Utwardzenie komponentów `WebView` (`ClinicsMapScreen` i `TermsAndPrivacyScreen`)**: Wyłączono dostęp do plików i treści (`allowFileAccess = false`, `allowContentAccess = false`), zablokowano treść mieszaną (`MIXED_CONTENT_NEVER_ALLOW`), wyłączono geolokację w widoku mapy oraz dodano `shouldOverrideUrlLoading` (zezwolenie wyłącznie na `https://www.openstreetmap.org` lub lokalny `file:///android_asset/`) i `handler?.cancel()` w `onReceivedSslError`.
   * *Dowód/Źródło*: [`ClinicsMapScreen.kt`](file:///C:/Users/Michal/MobilePatient/app/src/main/java/pl/polsl/mobilepatient/ui/map/ClinicsMapScreen.kt#L286-L322) linie 286–322, [`TermsAndPrivacyScreen.kt`](file:///C:/Users/Michal/MobilePatient/app/src/main/java/pl/polsl/mobilepatient/ui/legal/TermsAndPrivacyScreen.kt#L162-L194) linie 162–194. OWASP MASTG-PLATFORM-2.
4. **Całkowite usunięcie logowania do `Logcat`**: Usunięto wszystkie wywołania `Log.e` z warstw repozytoriów (`AdminRepository.kt`, `DoctorRepository.kt`, `PatientRepository.kt`) oraz ViewModeli (`AdminAuditLogsViewModel.kt`). W Ktor nie jest zainstalowany plugin `Logging`. Błędy są przekazywane wyłącznie w typowanych obiektach `Result<T>` do warstwy UI z bezpiecznymi komunikatami dla użytkownika.
   * *Dowód/Źródło*: [`AdminRepository.kt`](file:///C:/Users/Michal/MobilePatient/app/src/main/java/pl/polsl/mobilepatient/data/repository/AdminRepository.kt), [`DoctorRepository.kt`](file:///C:/Users/Michal/MobilePatient/app/src/main/java/pl/polsl/mobilepatient/data/repository/DoctorRepository.kt), [`PatientRepository.kt`](file:///C:/Users/Michal/MobilePatient/app/src/main/java/pl/polsl/mobilepatient/data/repository/PatientRepository.kt) — brak wystąpień `android.util.Log` w `app/src/main`. OWASP MASTG-STORAGE.
