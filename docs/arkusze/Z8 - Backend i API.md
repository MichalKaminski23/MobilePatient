# Arkusz sekcji – „Jak to dotyczy naszej aplikacji?”

## Nagłówek

| Pole                   | Wartość                                                            |
|------------------------|--------------------------------------------------------------------|
| **Sekcja / aplikacja** | MobilnyPacjent                                                     |
| **Technologia**        | Android (Kotlin, Jetpack Compose) + Supabase                       |
| **Zajęcia nr**         | 8                                                                  |
| **Temat zajęć**        | Backend i API (OWASP API Top 10 + półmetek)                        |
| **Obszar MASVS**       | MASVS-AUTH / OWASP API Top 10 (API1, API3, API4, API5, API8, API9) |
| **Osoby obecne**       | Michał Kamiński, Patryk Czakon                                     |

---

## 0. Status z poprzedniego tygodnia

| Zadanie                                                               | Status (zrobione / częściowo / nie) | Dowód                                                                                                                                                                                                                                   |
|-----------------------------------------------------------------------|-------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Audyt endpointów API i polityk RLS po stronie serwera (Z8)**        | Zrobione                            | Przeprowadzono pełny audyt SQL/RLS i repozytoriów, wdrożono poprawki na Supabase i w 6 repozytoriach Kotlin, zweryfikowano pełną macierz K2 (**10/10 PASS** w `docs/api/wyniki-k2.md`, w tym `HTTP 429 po 30 probach`), sprawdzono **Security Advisor (0 błędów `ERROR`)** i zaktualizowano `docs/api/raport-api.md`. |
| **Ukończenie dokumentacji (`docs/raport-siec.md`)**                   | Zrobione                            | Zaktualizowano `docs/siec/raport-siec.md` (mapa połączeń z diagramem, wszystkie 8 scenariuszy testowych, tabela konfiguracji sieci oraz 4 decyzje z dowodami w kodzie i konfiguracji).                                                 |

---

## 1. Gdzie to zagrożenie występuje u nas?

| Miejsce w aplikacji / backendzie                                                     | Jakie dane lub funkcja są zagrożone                                                                                                                                                                          | Klasyfikacja danych              |
|--------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------|
| **PostgREST: `public.profiles` (`/rest/v1/profiles`) i trigger `handle_new_user()`** | Dane osobowe (imię, nazwisko, PESEL, telefon, adres), rola użytkownika (`role`) oraz flaga `must_change_password`. Podatność na BOLA (API1), nadmiarowy odczyt pól oraz masowe przypisanie roli (API3).      | Krytyczne / Poufne               |
| **Supabase Storage: bucket `medical-scans` (`/storage/v1/object/*`) i `medical_files`** | Skany wyników badań, zdjęcia diagnoz i dokumenty PDF pacjentów. Brak weryfikacji właściciela i relacji lekarz–pacjent w polityce `storage.objects` umożliwia pobranie, nadpisanie lub usunięcie cudzych plików (API1). | Szczególnie wrażliwe             |
| **PostgREST: `medical_records`, `prescriptions`, `appointments`, `doctor_patients`** | Historia wizyt, opisy diagnoz, e-recepty (kody i leki) oraz przypisania lekarzy do pacjentów. Ryzyko operacji na nieprzypisanych pacjentach (T05 / API1), eskalacji funkcji (API5) i modyfikacji niedozwolonych kolumn (API3). | Szczególnie wrażliwe             |
| **PostgREST: `public.audit_logs` (`/rest/v1/audit_logs`)**                           | Integralność i niezaprzeczalność dziennika zdarzeń (`actor_id`, `action`, `entity_id`). Zbyt luźna polityka `INSERT` umożliwia podszycie się pod innego aktora (T11).                                        | Wysokie / Integralność           |
| **Supabase Auth (`/auth/v1/token`, `/auth/v1/signup`, `/auth/v1/user`)**             | Proces logowania, rejestracji i zmiany hasła. Ryzyko ataków brute-force (T10 / API4) oraz publicznej samorejestracji z podanym polem `role` w `raw_user_meta_data` (API3 / API5).                            | Krytyczne / Poufne               |
| **Operacje listujące i przesyłanie plików (`*Repository.kt`, `03-storage.sql`)**     | Dostępność backendu i wyciek informacji o błędach: brak paginacji/limitów zapytań, brak limitów rozmiaru i MIME w buckecie (API4 / T14) oraz surowe komunikaty wyjątków w wybranych metodach (API8).         | Średnie / Dostępność             |

---

## 2. Co już mamy?

* **Utwardzone polityki RLS na wszystkich 8 tabelach i w `storage.objects` (`04-polityki.sql`):** Wszystkie polityki niepubliczne wymagają `TO authenticated`, weryfikują właściciela (`auth.uid()`) oraz funkcje `SECURITY DEFINER SET search_path = public` (`is_admin()`, `is_doctor()`, `has_role()`, `is_assigned_doctor()`, `can_access_patient_folder()`).
* **Ochrona przed Mass Assignment i nadmiarowym odczytem (`02-funkcje.sql`):** Trigger `handle_new_user()` zawsze ustawia `role = 'patient'` i `must_change_password = false`; triggery `BEFORE UPDATE` (`guard_profile_update`, `guard_prescription_update`, `guard_appointment_update`) blokują niedozwolone zmiany kolumn kodem `42501`; funkcje RPC `get_public_doctors()` i `list_assignable_patients()` zwracają minimalne kolumny.
* **Prywatny bucket Storage z limitami (`03-storage.sql`) i poprawione repozytoria Kotlin:** Limit `10 MB` i dozwolone typy MIME (`JPG/PNG/WEBP/PDF`), jawny wybór kolumn `Columns.list(...)`, `limit(200)` na listach, usunięcie `publicUrl()` w `DoctorRepository.kt`, skrócenie `Signed URL` do 1h oraz generyczne komunikaty błędów (brak wycieku `e.message` i brak logów `Logcat`).
* **Niemodyfikowalny dziennik audytu (`audit_logs`) bez spoofingu `actor_id`:** Polityka `INSERT` wymusza `actor_id = auth.uid()`, brak polityk `UPDATE`/`DELETE`.
* **Komplet dokumentacji Z8, skrypt K2 i dokumenty Półmetka:** Zaktualizowany raport `docs/api/raport-api.md`, powtarzalny skrypt testowy `docs/api/test-macierz-autoryzacji.ps1` z wynikami na żywej bazie (`docs/api/wyniki-k2.md` — **10/10 PASS**, `FAIL=0`, `SKIP=0`), audyt **Security Advisor (0 błędów `ERROR`)** + przeniesienie funkcji wewnętrznych do schematu `private`, zweryfikowany build `:app:assembleRelease` oraz dokumenty Półmetka: `docs/threat-model/threat-model-v2.md`, `docs/polmetek/checklista-masvs.md`, `docs/polmetek/otwarte-problemy.md`.

---

## 3. Czego brakuje?

| Luka / zagrożenie | Gdzie | Ryzyko (niskie / średnie / wysokie) | Dlaczego takie ryzyko |
| --- | --- | --- | --- |
| **Wgranie aktualizacji schematu `private` w Supabase i opcjonalna weryfikacja `max_rows` PostgREST** | `02-funkcje.sql`, `04-polityki.sql` (T14 / API9) | **Niskie** | Eliminuje 13 z 16 ostrzeżeń `WARN` (`0028`/`0029`) w Supabase Security Advisor; pozostałe 2 to celowe RPC dla `authenticated`, a `auth_leaked_password_protection` wymaga planu Pro. |
| **Zabezpieczenie deep linku `medapp://patient/...` oraz pełny audyt wejść i `WebView`** | `AndroidManifest.xml`, `MainActivity.kt`, `ClinicsMapScreen.kt`, `TermsAndPrivacyScreen.kt` (T08, T09) | **Wysokie / Średnie** | Zaplanowane na Zajęcia 9 („Wejścia do aplikacji” — K3). |
| **Produkcyjny podpis APK `release` + R8 oraz przejście z `Signed URL` na autoryzowany `ImageLoader`** | `app/build.gradle.kts:47`, `PatientRepository.kt`, `DoctorRepository.kt` | **Średnie / Niskie** | Zapisane w `docs/polmetek/otwarte-problemy.md` jako zadania na kolejne zajęcia (Z10–Z11). |

---

## 4. Jak to rozwiązuje nasza platforma?

| Mechanizm / biblioteka | Do czego go użyjemy | Pułapki i ograniczenia |
| --- | --- | --- |
| **PostgreSQL Row-Level Security (RLS) + funkcje `SECURITY DEFINER`** | Wymuszanie autoryzacji na poziomie obiektu (API1) i funkcji/roli (API5) bezpośrednio w PostgreSQL (`is_admin()`, `is_doctor()`, `is_assigned_doctor(patient_id)`), niezależnie od aplikacji klienckiej. | Klucz `SUPABASE_ANON_KEY` jest publiczny z założenia — brak klauzuli `TO authenticated` lub nadmiernie szeroki warunek `OR` natychmiast otwiera dane dla wszystkich. Po każdej migracji należy sprawdzać Supabase Security Advisor. |
| **Triggery `BEFORE UPDATE` / `handle_new_user()` i funkcje RPC (`get_public_doctors`, `list_assignable_patients`)** | Ochrona przed Mass Assignment (API3): sztywne przypisywanie `role = 'patient'` przy samorejestracji, blokada edycji `role`/`must_change_password` przez zwykłego użytkownika oraz wystawienie tylko minimalnych kolumn (bez wywoływania ostrzeżeń `Security Definer View` w Security Advisor). | Wszystkie funkcje `SECURITY DEFINER` muszą ustawiać `SET search_path = public` i mieć odebrane `EXECUTE` od roli `anon`. |
| **Polityki `storage.objects` (`storage.foldername(name)`) + parametry bucketu** | Izolacja skanów w katalogach `<patient_id>/*` wyłącznie dla właściciela i przypisanego lekarza oraz serwerowe limity `file_size_limit` (10 MB) i `allowed_mime_types`. | Wymaga spójnego nazewnictwa ścieżek (`<patient_id>/<timestamp>_<nazwa>`) oraz przesyłania jawnego nagłówka `Content-Type` przy uploadzie. |
| **Supabase Auth Rate Limiting + testy macierzy (Bruno / `curl` / mitmproxy)** | Ograniczenie ataków brute-force (API4 / T10) oraz powtarzalna weryfikacja 10 scenariuszy macierzy autoryzacji na dwóch kontach (Pacjent A vs Pacjent B, Pacjent -> Admin, Lekarz nieprzypisany). | Testy muszą wykonywać bezpośrednie żądania HTTP do REST/Storage/Auth API z pominięciem UI aplikacji — ukryty przycisk w interfejsie nie stanowi zabezpieczenia. |

---

## 5. Plan na kolejny tydzień (Praca w domu Z8 + Przygotowanie do Z9)

| Zadanie | Osoba | Jak udowodnimy, że działa | Pozycja w checkliście MASVS / OWASP |
| --- | --- | --- | --- |
| **K2 (opcjonalne doczyszczenie): Uruchomienie zaktualizowanych `02-funkcje.sql` + `04-polityki.sql` (schemat `private`)** | Patryk Czakon | Ponowny skan Supabase Security Advisor pokazujący 0 błędów `ERROR` i 0 ostrzeżeń `0028` dla `anon` (wszystkie 10/10 testów K2 już zaliczone). | OWASP API9; MASVS-AUTH |
| **Demo buildu `release` na urządzeniu (kryterium Półmetka)** | Michał Kamiński, Patryk Czakon | Zbudowany i uruchomiony wariant `release` na urządzeniu/emulatorze potwierdzający działanie po poprawkach Z3–Z8. | MASVS (Z3–Z8) |
| **K3: Przygotowanie do Zajęć 9 (Wejścia do aplikacji)** | Michał Kamiński | Gotowa lista wszystkich wejść aplikacji (deep link `medapp://patient/...`, oba `WebView`, komponenty IPC, pickery i intenty wychodzące) w `docs/wejscia/lista-wejsc.md`. | MASVS-PLATFORM |
