# Model zagrożeń v2 — MobilnyPacjent (Półmetek · Zajęcia 8)

Aktualizacja [modelu zagrożeń v1](threat-model-v1.md) na etap **Półmetka (Zajęcia 8)** — każde zagrożenie (`T01`–`T14`) posiada aktualny status (`Zamknięte` / `Otwarte`), opis wdrożonych zabezpieczeń lub pozostałych działań oraz bezpośrednie linki do dowodów w kodzie i raportach.

## Podsumowanie statusów (aktualizacja po Z9 · 2026-12-18)

| Status | Liczba | Zagrożenia |
| --- | :---: | --- |
| **Zamknięte** | **12** | T01, T02, T03, T04, T05, T06, T07, T08, T09, T10, T11, T13 |
| **Otwarte** | **2** | T12 (Z12), T14 (Z10) |

---

## Tabela zbiorcza zagrożeń (v2)

| ID | Zagrożenie | STRIDE | Ryzyko | Obszar MASVS / OWASP | Status | Link do dowodu / wdrożenia |
| --- | --- | :---: | :---: | --- | :---: | --- |
| **T01** | Kradzież tokenu sesji | S | Wysokie | MASVS-STORAGE, MASVS-AUTH | **Zamknięte** | [EncryptedSessionManager.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/EncryptedSessionManager.kt), [SessionTimeoutManager.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/SessionTimeoutManager.kt), [raport-po.md](../storage/raport-po.md), [raport-sesje.md](../sesje/raport-sesje.md) |
| **T02** | Przechwycenie lub modyfikacja komunikacji | T, I | Średnie | MASVS-NETWORK | **Zamknięte** | [network_security_config.xml](../../app/src/main/res/xml/network_security_config.xml), [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L42), [raport-siec.md](../siec/raport-siec.md) |
| **T03** | Odczyt danych innego pacjenta (BOLA) | E, I | Wysokie | MASVS-AUTH, OWASP API1 | **Zamknięte** | [04-polityki.sql](../baza%20danych/04-polityki.sql#L44-L265), [raport-api.md](../api/raport-api.md), [wyniki-k2.md](../api/wyniki-k2.md) |
| **T04** | Nieautoryzowana zmiana roli użytkownika | T, E | Wysokie | MASVS-AUTH, OWASP API3/API5 | **Zamknięte** | [02-funkcje.sql](../baza%20danych/02-funkcje.sql#L7-L139), [04-polityki.sql](../baza%20danych/04-polityki.sql#L71-L85), [wyniki-k2.md](../api/wyniki-k2.md) |
| **T05** | Dostęp lekarza do nieprzypisanego pacjenta | E | Wysokie | MASVS-AUTH, OWASP API1/API5 | **Zamknięte** | [02-funkcje.sql](../baza%20danych/02-funkcje.sql#L66-L246), [04-polityki.sql](../baza%20danych/04-polityki.sql#L51-L265), [DoctorRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/DoctorRepository.kt), [wyniki-k2.md](../api/wyniki-k2.md) |
| **T06** | Nieautoryzowany dostęp do skanów medycznych | I | Wysokie | MASVS-STORAGE, OWASP API1 | **Zamknięte** | [03-storage.sql](../baza%20danych/03-storage.sql), [04-polityki.sql](../baza%20danych/04-polityki.sql#L271-L307), [PatientRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/PatientRepository.kt), [DoctorRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/DoctorRepository.kt), [wyniki-k2.md](../api/wyniki-k2.md) |
| **T07** | Ujawnienie danych wrażliwych w logach | I | Wysokie | MASVS-STORAGE, OWASP API8 | **Zamknięte** | [raport-po.md](../storage/raport-po.md), [raport-siec.md](../siec/raport-siec.md) (usunięto wszystkie wywołania `android.util.Log` z `app/src/main`) |
| **T08** | Niebezpieczny deep link (`medapp://patient/...`) | S, E | Wysokie | MASVS-PLATFORM, MASVS-AUTH | **Zamknięte** *(Z9)* | [InputValidator.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/InputValidator.kt), [MainActivity.kt](../../app/src/main/java/pl/polsl/mobilepatient/MainActivity.kt#L16-L44), [DoctorViewModel.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/doctor/DoctorViewModel.kt#L60-L68), [raport-wejscia.md](../wejscia/raport-wejscia.md) |
| **T09** | Niebezpieczna zawartość WebView | T, I | Średnie | MASVS-PLATFORM | **Zamknięte** *(Z9)* | [TermsAndPrivacyScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/legal/TermsAndPrivacyScreen.kt#L156-L222), [ClinicsMapScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/map/ClinicsMapScreen.kt#L264-L329), [raport-wejscia.md](../wejscia/raport-wejscia.md) |
| **T10** | Atak na dostępność logowania (brute-force) | D | Średnie | MASVS-AUTH, OWASP API4 | **Zamknięte** | [raport-sesje.md](../sesje/raport-sesje.md), [raport-api.md](../api/raport-api.md), [wyniki-k2.md](../api/wyniki-k2.md) (**HTTP 429 po 30 próbach**) |
| **T11** | Brak możliwości ustalenia autora operacji | R | Średnie | MASVS-CODE, OWASP API8 | **Zamknięte** | [04-polityki.sql](../baza%20danych/04-polityki.sql#L313-L320), [AuditLogRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/AuditLogRepository.kt), [wyniki-k2.md](../api/wyniki-k2.md) |
| **T12** | Ujawnienie danych w powiadomieniach | I | Wysokie | MASVS-PLATFORM, MASVS-PRIVACY | **Otwarte** *(częściowo wdrożone; audyt Z12)* | [NotificationHelper.kt](../../app/src/main/java/pl/polsl/mobilepatient/notifications/NotificationHelper.kt#L35-L115), [otwarte-problemy.md](../polmetek/otwarte-problemy.md) |
| **T13** | Ujawnienie danych przez zrzuty ekranu | I | Wysokie | MASVS-PLATFORM, MASVS-PRIVACY | **Zamknięte** | [MainActivity.kt](../../app/src/main/java/pl/polsl/mobilepatient/MainActivity.kt#L17-L20), [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L47), [raport-po.md](../storage/raport-po.md) |
| **T14** | Przeciążenie backendu | D | Niskie | MASVS-NETWORK, OWASP API4 | **Otwarte** *(częściowo wdrożone; weryfikacja Z8 K2)* | [03-storage.sql](../baza%20danych/03-storage.sql), [PatientRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/PatientRepository.kt), [otwarte-problemy.md](../polmetek/otwarte-problemy.md) |

---

## Szczegóły zmian od wersji v1

* **T01 (Zamknięte):** Wdrożono sprzętowo szyfrowane `EncryptedSharedPreferences` (`AES256_GCM` / `AES256_SIV`), blokadę backupów (`allowBackup="false"`, `data_extraction_rules.xml`), wygasanie sesji po 15 minutach bezczynności, globalne wylogowanie (`SignOutScope.GLOBAL`) i walidację sesji na `ON_RESUME`.
* **T02 (Zamknięte):** Wdrożono `network_security_config.xml` z `cleartextTrafficPermitted="false"`, zaufaniem wyłącznie dla CA systemowych w `release` oraz 4 pinami SPKI SHA-256 dla `supabase.co` (GTS WE1, GTS Root R4 + backup Let's Encrypt YR1, ISRG Root X1).
* **T03–T06 (Zamknięte — zweryfikowane na żywej bazie):** Usunięto otwarte reguły `profiles` i `storage.objects`, dodano funkcje w nieeksponowanym schemacie `private` (`is_doctor`, `is_assigned_doctor`, `can_access_patient_folder`), triggery `BEFORE UPDATE` blokujące Mass Assignment, bezpieczny trigger `handle_new_user()` oraz RPC o minimalnym zakresie pól (`get_public_doctors`, `list_assignable_patients`). Potwierdzono skryptem [test-macierz-autoryzacji.ps1](../api/test-macierz-autoryzacji.ps1) — wynik **10/10 PASS** w [wyniki-k2.md](../api/wyniki-k2.md).
* **T07 (Zamknięte):** Usunięto wszystkie wywołania `android.util.Log` z `app/src/main`, brak pluginu logowania HTTP w Ktor, dodano mapowanie błędów na generyczne komunikaty użytkownika.
* **T08 (Zamknięte — Z9):** Wdrożono `InputValidator.extractValidPatientId()` (ścisły 36-znakowy UUID w 1 segmencie, odrzucanie query/fragment), odświeżanie stanu w `MainActivity.onNewIntent()`, walidację UUID w `DoctorViewModel.selectPatient()` i bramkę roli `doctor` + RLS. Potwierdzono serią testów negatywnych `adb` na buildzie `release` (`10/10 PASS` w [raport-wejscia.md](../wejscia/raport-wejscia.md)).
* **T09 (Zamknięte — Z9):** Wyłączono zbędny `javaScriptEnabled = false` i `domStorageEnabled = false` w `TermsAndPrivacyScreen.kt`, dodano walidację współrzędnych `InputValidator.sanitizeCoordinates()` i dialera `sanitizePhoneForDialer()` w `ClinicsMapScreen.kt`, zachowano `allowFileAccess=false`, whitelist domen i brak `addJavascriptInterface` (0 trafień). Zweryfikowano na buildzie `release` ([raport-wejscia.md](../wejscia/raport-wejscia.md)).
* **T10 (Zamknięte):** Potwierdzono skryptem `-RunRateLimitTest` aktywny rate limiter Supabase GoTrue na `/auth/v1/token` — serwer zablokował próby kodem **HTTP 429 Too Many Requests po 30 nieudanych próbach** ([wyniki-k2.md](../api/wyniki-k2.md)).
* **T11 (Zamknięte):** Dziennik `audit_logs` rejestruje kluczowe zdarzenia (logowanie, wylogowanie, zmiana hasła, operacje na dokumentacji/receptach/plikach/rolach), wymusza `actor_id = auth.uid()` po stronie RLS i nie posiada polityk `UPDATE`/`DELETE`.
* **T12 (Otwarte — Z12):** W `NotificationHelper.kt` ustawiono `VISIBILITY_PRIVATE` oraz publiczną wersję powiadomienia bez danych wrażliwych; pozostały formalny test na ekranie blokady i audyt prywatności (Zajęcia 12).
* **T13 (Zamknięte):** Włączono `FLAG_SECURE` w `MainActivity.kt` i `excludeFromRecents="true"` w `AndroidManifest.xml`; potwierdzono czarnym zrzutem w `adb exec-out screencap`.
* **T14 (Otwarte — Z8 K2):** Dodano limity 200 wierszy w repozytoriach, 100 w RPC oraz limit 10 MB / dozwolone MIME w `storage.buckets`; pozostała weryfikacja `max_rows` w panelu PostgREST i kontrolowany test obciążeniowy.
