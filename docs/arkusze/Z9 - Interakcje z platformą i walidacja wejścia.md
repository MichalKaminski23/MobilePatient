# Arkusz sekcji – „Jak to dotyczy naszej aplikacji?”

## Nagłówek

| Pole                   | Wartość                                                                 |
|------------------------|-------------------------------------------------------------------------|
| **Sekcja / aplikacja** | MobilnyPacjent                                                          |
| **Technologia**        | Android (Kotlin, Jetpack Compose) + Supabase                            |
| **Zajęcia nr**         | 9                                                                       |
| **Temat zajęć**        | Interakcje z platformą i walidacja wejścia (deep linki, WebView, IPC)   |
| **Obszar MASVS**       | MASVS-PLATFORM / OWASP M4:2024 (Insufficient Input/Output Validation)   |
| **Osoby obecne**       | Michał Kamiński, Patryk Czakon                                          |

---

## 0. Status z poprzedniego tygodnia

| Zadanie | Status (zrobione / częściowo / nie) | Dowód |
| --- | --- | --- |
| **K1/K2 (Z8): Poprawki RLS/repozytoriów, Macierz Autoryzacji (10/10), Security Advisor i dokumenty Półmetka** | Zrobione | Wdrożono i uporządkowano `01-schemat.sql`–`05-dane_testowe.sql` (schemat `private` dla funkcji wewnętrznych), uruchomiono `docs/api/test-macierz-autoryzacji.ps1` (**10/10 PASS** w `docs/api/wyniki-k2.md`, w tym `HTTP 429 po 30 probach`), **0 błędów `ERROR`** w Security Advisor, zbudowano `:app:assembleRelease` oraz utworzono komplet Półmetka (`docs/threat-model/threat-model-v2.md`, `docs/polmetek/checklista-masvs.md`, `docs/polmetek/otwarte-problemy.md`). |
| **K3 (Przygotowanie do Z9): Lista wszystkich wejść aplikacji** | Zrobione | Utworzono `docs/wejscia/lista-wejsc.md` oraz pełny raport `docs/wejscia/raport-wejscia.md` z analizą kodu i scalonego manifestu `release`. |

---

## 1. Gdzie to zagrożenie występuje u nas?

| Miejsce w aplikacji | Jakie dane lub funkcja są zagrożone | Klasyfikacja danych |
| --- | --- | --- |
| **Deep link `medapp://patient/<uuid>` (`AndroidManifest.xml`, `MainActivity.kt`, `MobilePatientApp.kt`, `DoctorDashboardScreen.kt`)** | Nawigacja do karty pacjenta lekarza z zewnętrznego URI (`BROWSABLE`). Ryzyko wstrzyknięcia niepoprawnych/złośliwych ciągów w `<id>`, braku aktualizacji w `onNewIntent()` oraz przechwycenia własnego schematu `medapp://` (T08). | Szczególnie wrażliwe (dane pacjenta) |
| **`WebView` — Regulamin i RODO (`TermsAndPrivacyScreen.kt`, `assets/legal/regulamin_rodo.html`)** | Renderowanie lokalnego pliku HTML (ryzyko zbędnego uruchomienia JS lub dostępu do plików lokalnych `file://` — T09). | Publiczne / integralność aplikacji |
| **`WebView` — Mapa placówek (`ClinicsMapScreen.kt`)** | Ładowanie zewnętrznego zasobu `openstreetmap.org` z parametrami `lat`/`lng` podstawianymi do URL oraz uruchamianie intentów wychodzących `tel:` i `geo:` (T09). | Publiczne / interakcja z platformą |
| **Pickery i upload skanów (`PatientScansScreen.kt`, `DoctorPatientScansScreen.kt`, `DocumentUploadDialog.kt`, `PatientRepository.kt`, `DoctorRepository.kt`)** | Odbiór plików z zewnętrznych dostawców (`GetContent`, `PickVisualMedia`, aparat): ryzyko OOM przy dużym pliku, podszycia formatu (fałszywy PDF/obraz) oraz znaków specjalnych / `..` w nazwie pliku. | Szczególnie wrażliwe (skany medyczne) |
| **Komponenty IPC (własne i z bibliotek w scalonym manifeście `release`)** | `MainActivity` (`exported="true"`), `AppointmentReminderReceiver` (`exported="false"`), `androidx.startup.InitializationProvider` (`exported="false"`), `androidx.profileinstaller.ProfileInstallReceiver` (`permission="android.permission.DUMP"`). | Poufne / integralność IPC |

---

## 2. Co już mamy?

* **Utwardzony deep link `medapp://patient/<uuid>` (K1 — T08):** Centralny walidator `InputValidator.extractValidPatientId()` (`data/security/InputValidator.kt`) akceptuje wyłącznie ścisły 36-znakowy UUID w pojedynczym segmencie ścieżki bez parametrów query/fragment; `MainActivity.kt` używa `mutableStateOf` odświeżanego w `onNewIntent()`, `DoctorViewModel.selectPatient()` powtarza kontrolę UUID, a deep link trafia wyłącznie do panelu zalogowanego lekarza za bramką RLS.
* **Utwardzone oba komponenty `WebView` (K1 — T09):** W `TermsAndPrivacyScreen.kt` wyłączono zbędne `javaScriptEnabled = false` i `domStorageEnabled = false` (usunięto `@SuppressLint("SetJavaScriptEnabled")`). W `ClinicsMapScreen.kt` dodano walidację zakresu/skończoności współrzędnych (`InputValidator.sanitizeCoordinates`) oraz białą listę numeru telefonu w `openDialer()` (`InputValidator.sanitizePhoneForDialer`). Oba `WebView` mają `allowFileAccess = false`, `allowContentAccess = false`, `MIXED_CONTENT_NEVER_ALLOW`, brak `addJavascriptInterface`/`evaluateJavascript`, ścisłą whitelistę hostów/prefiksu i `onReceivedSslError -> cancel()`.
* **Walidacja i bezpieczny odczyt plików wejściowych (K1 — OWASP M4):** `DocumentUploadDialog.kt` używa ograniczonego odczytu strumienia `InputValidator.readStreamBounded()` (limit 10 MB w buforze 8 KB bez ryzyka OOM), limitu 100 znaków dla nazwy pliku oraz weryfikacji magic bytes (`%PDF-`, JPEG, PNG, WEBP). `PatientRepository.kt` i `DoctorRepository.kt` powtarzają weryfikację magic bytes i sanityzują nazwę pliku oraz `storage_path` (usuwanie `..`, separatorów i znaków kontrolnych).
* **Czysty scalony manifest `release`, bezpieczne IPC i brak lokalnego SQLite:** Zweryfikowano scalony manifest `release` (`AppointmentReminderReceiver` i `InitializationProvider` mają `exported="false"`, `ProfileInstallReceiver` chroniony `android.permission.DUMP`), wszystkie `PendingIntent` z `FLAG_IMMUTABLE`, brak `rawQuery`/SQLite, brak ZIP i brak `ClipboardManager`.
* **Kompilacja, weryfikacja dynamiczna K2 na buildzie `release`, skan MobSF (K3) i dokumentacja Z9:** Zbudowano czysto `:app:assembleDebug` i `:app:assembleRelease`, zainstalowano `app-release.apk` (`pkgFlags=[ HAS_CODE ALLOW_CLEAR_USER_DATA ]`, bez `DEBUGGABLE`) na `emulator-5554` i wykonano pełną serię 10 scenariuszy negatywnych K2 (**10/10 PASS**: 0 crashy — stały `PID 13013`, 0 błędów w `logcat`, `pm get-app-links` puste, `Enqueued broadcast ... AppointmentReminderReceiver: 0`, panel pacjenta ignoruje deep link, `Regulamin i RODO` działa z wyłączonym JS, `fake_scan.pdf` odrzucone komunikatem o niezgodnym formacie). Wykonano również przygotowanie do Z10 (**K3**): skan `app-release.apk` w **MobSF** (wynik `62/100`, 0 trackerów, pełny raport PDF w `docs/jakosc/mobsf-raport-release.pdf` i triaż w `docs/jakosc/raport-mobsf.md`) oraz pełną listę zależności (`docs/jakosc/lista-zaleznosci.md` + `docs/jakosc/release-dependencies.txt`). Zagrożenia **T08 i T09 zamknięto** w modelu zagrożeń v2 i checkliście MASVS.

---

## 3. Czego brakuje?

| Luka / zagrożenie | Gdzie | Ryzyko (niskie / średnie / wysokie) | Dlaczego takie ryzyko |
| --- | --- | --- | --- |
| **Brak otwartych luk z zakresu Z9 (K1, K2 i K3 zrealizowane)** | — | **Niskie** | Wszystkie punkty z Z9 i przygotowania do Z10 są wykonane; dalsze działania z triażu MobSF/zależności (podpis release + R8 `OP-04`, aktualizacja `biometric` z `1.2.0-alpha05` do `1.4.0`, usunięcie nieużywanych wpisów map Google z `libs.versions.toml`, weryfikacja pliku tymczasowego w `ScanPreviewDialog.kt`) wchodzą w zakres Zajęć 10. |

---

## 4. Jak to rozwiązuje nasza platforma?

| Mechanizm / biblioteka | Do czego go użyjemy | Pułapki i ograniczenia |
| --- | --- | --- |
| **Walidacja UUID (`InputValidator`) + stan `mutableStateOf` w `MainActivity.onNewIntent()`** | Akceptacja wyłącznie poprawnego formatu UUID z `medapp://patient/<uuid>`, odrzucanie nadmiarowych segmentów/parametrów oraz przekazywanie linku wyłącznie jako nawigacji po uwierzytelnieniu lekarza. | Własny schemat `medapp://` może zarejestrować dowolna aplikacja w systemie — dlatego nigdy nie wolno używać go do przekierowań logowania, tokenów OAuth ani resetu hasła (tam wymagane są Android App Links z `autoVerify="true"` i `assetlinks.json`). |
| **`WebView` (`WebSettings` + `WebViewClient`)** | Wyłączone `javaScriptEnabled` i `domStorageEnabled` w statycznym `TermsAndPrivacyScreen.kt`, walidacja zakresu `lat`/`lng` w `ClinicsMapScreen.kt`, ścisłe porównanie `url.scheme == "https"` i `url.host` (bez `contains`/`endsWith`), `allowFileAccess = false`, `onReceivedSslError -> cancel()`. | W Androidzie `WebView` nie wspiera `addJavascriptInterface` bezpiecznie na niezaufanych stronach — w naszej aplikacji całkowicie rezygnujemy z mostu JS. |
| **Ograniczony odczyt `InputStream` + magic bytes + sanityzacja nazw plików** | Odczyt strumienia z `ContentResolver` w buforze 8 KB z twardym limitem `10 MB` (bez OOM), weryfikacja sygnatur binarnych (`%PDF-`, JPEG, PNG, WEBP) oraz usuwanie `..` i przycinanie długości nazwy pliku przed uploadem. | Sam nagłówek `MIME` z `ContentResolver` pochodzi od zewnętrznej aplikacji i nie gwarantuje rzeczywistej zawartości pliku — weryfikujemy zarówno magic bytes po stronie klienta, jak i limity bucketu po stronie serwera. |
| **Android IPC (`exported="false"`, `FLAG_IMMUTABLE`) + scalony manifest `release`** | Weryfikacja nie tylko własnego `AndroidManifest.xml`, ale też komponentów wstrzykiwanych przez biblioteki (`InitializationProvider`, `ProfileInstallReceiver`) w scalonym manifeście `release`. | Nowe zależności Gradle mogą po cichu dodawać eksportowane komponenty (`Activity`/`Receiver`/`Provider`) — wymagany przegląd po aktualizacjach (Z10: MobSF). |

---

## 5. Plan na kolejny tydzień (Praca w domu Z9 + Przygotowanie do Z10)

| Zadanie | Osoba | Jak udowodnimy, że działa | Pozycja w checkliście MASVS / OWASP |
| --- | --- | --- | --- |
| **K1: Wdrożenie poprawek wejść z sekcji 1.3 (`raport-wejscia.md`)** *(Zrobione)* | Michał Kamiński | Wdrożono `InputValidator.kt`, poprawki w `MainActivity.kt`, `DoctorViewModel.kt`, `TermsAndPrivacyScreen.kt`, `ClinicsMapScreen.kt`, `DocumentUploadDialog.kt`, `PatientRepository.kt` i `DoctorRepository.kt`; pomyślny build `:app:assembleRelease`. | MASVS-PLATFORM-1, MASVS-PLATFORM-2; OWASP M4:2024 |
| **K2: Ponowne testy wrogich danych na buildzie `release` i zamknięcie T08/T09** *(Zrobione — 2026-12-18)* | Michał Kamiński, Patryk Czakon | Wykonano scenariusze 1–10 na `emulator-5554` (`app-release.apk`, **10/10 PASS**, stały `PID 13013`, 0 błędów w `logcat`, `fake_scan.pdf` odrzucone); wyniki w `docs/wejscia/raport-wejscia.md`, zamknięto `T08`/`T09` w `threat-model-v2.md`. | MASVS-PLATFORM; T08, T09 |
| **K3: Przygotowanie do Zajęć 10 (Jakość kodu i łańcuch dostaw)** *(Zrobione — 2026-12-18)* | Michał Kamiński, Patryk Czakon | Wykonano skan `app-release.apk` w **MobSF** (`docs/jakosc/mobsf-raport-release.pdf`, `docs/jakosc/raport-mobsf.md` — `62/100`, 0 trackerów) oraz pełną listę zależności (`docs/jakosc/lista-zaleznosci.md`, `docs/jakosc/release-dependencies.txt`). | MASVS-CODE, Supply Chain (Z10) |
