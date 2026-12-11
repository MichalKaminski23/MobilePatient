                                                                                                                                                                                              # Raport: backend i API — MobilePatient

## 1.1 Mapa endpointów

Poniższa tabela przedstawia zestawienie wszystkich endpointów API wykorzystywanych w aplikacji **MobilePatient** (architektura: Android/Kotlin + Supabase Backend jako usługa BaaS z bazą danych PostgreSQL, PostgREST API i Supabase Auth/Storage).

| Endpoint | Metoda | Kto może wywołać | Czyje dane zwraca / zmienia | Skąd ID użytkownika | Problem | Decyzja i źródło |
|---|---|---|---|---|---|---|
| `/auth/v1/signup` | `POST` | Anon / Nowy użytkownik | Tworzy nowe konto użytkownika (domyślna rola: `patient`) | Generowane przez Supabase Auth | Ryzyko rejestracji z podwyższoną rolą (Mass Assignment: `role='admin'`) | Rola przypisywana automatycznie w triggerze bazy danych; pole `role` ignorowane przy rejestracji z poziomu klienta (OWASP API3). |
| `/auth/v1/token` | `POST` | Niezalogowany / Zalogowany | Wydaje tokeny sesyjne (Access Token JWT, Refresh Token) | Dane z formularza logowania | Wyciek tokenu w SharedPreferences na urządzeniu z dostępem root | Użycie `EncryptedSessionManager` (Android Keystore + `EncryptedSharedPreferences` z AES-256-GCM) do przechowywania tokenu sesji (OWASP API2 / MASTG-STORAGE-5). |
| `/rest/v1/profiles` | `GET` | Zalogowany (Pacjent, Lekarz, Admin) | Odczyt profilu własnego lub pacjentów przypisanych do lekarza | `auth.uid()` z tokenu JWT | Bez RLS wyciek danych osobowych (PESEL, telefon, adres) wszystkich użytkowników | Włączone RLS: `CREATE POLICY "Odczyt własnego profilu"` (`auth.uid() = id`) oraz odczyt pacjentów przypisanych w tabeli `doctor_patients` (OWASP API1 BOLA). |
| `/rest/v1/profiles?id=eq.{id}` | `PATCH` | Zalogowany użytkownik lub Admin | Własny profil użytkownika / Dowolny profil (Admin) | `auth.uid()` z tokenu JWT | Próba zmiany własnej roli z `patient` na `admin` (Mass Assignment) | Zmiana roli wymaga uprawnień administratora weryfikowanych funkcją PL/pgSQL `public.is_admin()`; DTO `UpdateProfileRequest` ogranicza przesyłane pola (OWASP API3 & API5). |
| `/rest/v1/appointments` | `GET` | Zalogowany (Pacjent, Lekarz) | Wizyty przypisane do danego pacjenta (`patient_id`) lub lekarza (`doctor_id`) | `auth.uid()` z tokenu JWT | Dostęp do historii wizyt i diagnoz innych pacjentów po zmianie ID w zapytaniu | RLS: `FOR SELECT USING (doctor_id = auth.uid() OR patient_id = auth.uid())` — serwer bazodanowy automatycznie odrzuca żądanie o cudze obiekty (OWASP API1 BOLA). |
| `/rest/v1/appointments` | `POST` / `PATCH` | Zalogowany (Pacjent, Lekarz) | Rezerwacja wizyty lub zmiana jej statusu | `auth.uid()` z tokenu JWT | Tworzenie/modyfikowanie wizyt w imieniu niepowiązanych użytkowników | RLS: `FOR INSERT/UPDATE WITH CHECK (doctor_id = auth.uid() OR patient_id = auth.uid())` (OWASP API1 & API5). |
| `/rest/v1/medical_records` | `GET` | Zalogowany Pacjent lub Lekarz | Karty zdrowia i rozpoznania schorzeń | `auth.uid()` z tokenu JWT | Wyciek historii chorób i diagnoz nieprzypisanych pacjentów | RLS: `FOR SELECT USING (doctor_id = auth.uid() OR patient_id = auth.uid())` (OWASP API1 & API3). |
| `/rest/v1/medical_records` | `POST` / `PATCH` | Zalogowany Lekarz | Tworzenie lub edycja wpisu w karcie medycznej pacjenta | `auth.uid()` z tokenu JWT | Pacjent mógłby samodzielnie edytować wpisy lekarskie w swojej karcie | RLS: `FOR INSERT WITH CHECK (doctor_id = auth.uid())` — wyłącznie zweryfikowany lekarz może modyfikować dokumentację medyczną (OWASP API5). |
| `/rest/v1/prescriptions` | `GET` | Zalogowany Pacjent lub Lekarz | Wystawione e-recepty i kody dostępu | `auth.uid()` z tokenu JWT | Nieuprawniony dostęp do e-recept oraz kodów odbioru leków | RLS: `FOR SELECT USING (doctor_id = auth.uid() OR patient_id = auth.uid())` (OWASP API1). |
| `/rest/v1/prescriptions` | `POST` | Zalogowany Lekarz | Wystawienie nowej e-recepty pacjentowi | `auth.uid()` z tokenu JWT | Wystawianie recept przez osoby nieuprawnione (pacjentów) | RLS: `FOR INSERT WITH CHECK (doctor_id = auth.uid())` (OWASP API5). |
| `/rest/v1/medical_files` oraz `/storage/v1/object/medical-scans/...` | `GET` / `POST` / `DELETE` | Pacjent (właściciel) lub Lekarz prowadzący | Skany, pliki PDF oraz wyniki badań obrazowych | `auth.uid()` z tokenu JWT | Pobranie plików z bucketu S3/Supabase Storage przez bezpośredni, publiczny URL | RLS na tabeli `medical_files` oraz polityka bucketu `storage.objects` (`bucket_id = 'medical-scans'` oraz `patient_id = auth.uid() OR uploaded_by = auth.uid()`) + wywołanie signed URLs (OWASP API1 & API8). |
| `/rest/v1/clinics` | `GET` | Każdy (Anon / Zalogowany) | Publiczna lista placówek medycznych i przychodni | Brak (dane jawne) | Ryzyko nieuprawnionego dodawania lub usuwania placówek medycznych przez zwykłych użytkowników | Odczyt publiczny (`USING (true)`), natomiast modyfikacja (`INSERT`/`UPDATE`/`DELETE`) zarezerwowana wyłącznie dla `public.is_admin()` (OWASP API5). |
| `/rest/v1/audit_logs` | `GET` / `POST` | `GET`: Tylko Admin; `POST`: Zalogowani | Dziennik audytowy zdarzeń systemowych i bezpieczeństwa | `auth.uid()` z tokenu JWT | Dostęp zwykłego użytkownika do pełnych logów systemowych i historii zdarzeń innych osób | Odczyt dostępny wyłącznie dla administratora przez `is_admin()`; zapis umożliwiony dla zdarzeń audytowych zalogowanych użytkowników (`auth.uid() IS NOT NULL`) (OWASP API5). |

---

## 1.2 Macierz autoryzacji

W celu weryfikacji poprawności wdrożonych mechanizmów autoryzacji przeprowadzono testy przy użyciu narzędzia **cURL** / kolekcjach **Postman/Bruno** oraz natywnego klienta **Supabase SDK** na dwóch osobnych kontach testowych (**Konto A — Pacjent Jan Kowalski**, **Konto B — Pacjent Anna Nowak**) oraz kontach **Lekarza** i **Administratora**.

| Scenariusz testowy | Co powinno się stać | Co dzieje się u nas | Czym sprawdzić → dowód |
|---|---|---|---|
| **1. Bez tokenu lub z unieważnionym tokenem JWT** | Odrzucenie żądania z kodem HTTP 401 Unauthorized | API Supabase odrzuca zapytanie i zwraca błąd `401 Unauthorized` (`"message": "Invalid JWT"`) | `curl -i -H "apikey: SUPABASE_ANON_KEY" https://.../rest/v1/profiles` → **HTTP 401** |
| **2. Token Pacjenta A, próba odczytu profilu Pacjenta B (BOLA / API1)** | Pusta odpowiedź `[]` lub odrzucenie z brakiem uprawnień | PostgREST z włączonym RLS zwraca pustą tablicę JSON `[]`, nie ujawniając danych Pacjenta B | `curl -i -H "Authorization: Bearer TOKEN_PACJENTA_A" https://.../rest/v1/profiles?id=eq.ID_PACJENTA_B` → **Response: `[]`** |
| **3. Token Pacjenta A, próba odczytu kart medycznych Pacjenta B (BOLA / API1)** | Pusta odpowiedź `[]` bez możliwości wglądu w dokumentację medyczną innego pacjenta | Baza danych na podstawie reguły RLS `FOR SELECT USING (doctor_id = auth.uid() OR patient_id = auth.uid())` zwraca `[]` | Zapytanie z konta A na endpoint `/medical_records?patient_id=eq.ID_PACJENTA_B` → **Response: `[]`** |
| **4. Token Pacjenta A, próba przyznania sobie roli `admin` (Mass Assignment / API3)** | Modyfikacja odrzucona przez serwer; rola nie ulega zmianie | Polityka `Admin profiles update role` odrzuca zmianę. Serwer ignoruje pole `role` i nie modyfikuje wpisu | `curl -X PATCH -H "Authorization: Bearer TOKEN_PACJENTA_A" -d '{"role":"admin"}' https://.../rest/v1/profiles?id=eq.ID_PACJENTA_A` → **Brak zmiany roli** |
| **5. Token Pacjenta A, próba wywołania funkcji administratora (API5)** | Odrzucenie dostępu do logów audytowych systemowych (HTTP 403 / pusty wynik) | Funkcja PL/pgSQL `public.is_admin()` zwraca `false`, a RLS blokuje odczyt z tabeli `audit_logs` | Zapytanie z konta Pacjenta A na `/rest/v1/audit_logs` → **Response: `[]` (brak uprawnień)** |
| **6. BaaS z pominięciem aplikacji (użycie samego klucza `anon` z pliku APK)** | Zablokowany dostęp do wszelkich danych osobowych i dokumentacji medycznej | Wykonanie zapytania z kluczem `anon` zwraca wyłącznie publiczną listę przychodni (`/clinics`), dane osobowe są chronione | `curl -H "apikey: ANON_KEY" https://.../rest/v1/profiles` → **Response: `[]`** |
| **7. Zbędne / nadmiarowe pola w odpowiedzi (Excessive Data Exposure / API3)** | API powinno zwracać wyłącznie zadeklarowane pola DTO, bez haseł czy sekretów | Odpowiedź API profilu zwraca wyłącznie wytypowane pola `ProfileDto`. Hasła nie są przechowywane w schemacie `public` | Inspekcja odpowiedzi HTTP w proxy / REST Client — brak haseł i sekretów w JSON |
| **8. Próba pobrania skanu medycznego innego pacjenta z Supabase Storage (BOLA)** | Odmowa dostępu do pliku w magazynie chmurowym (HTTP 403 Forbidden / 404 Not Found) | Polityka RLS dla `storage.objects` sprawdzająca `bucket_id = 'medical-scans'` oraz `patient_id = auth.uid()` odrzuca zapytanie | `curl -H "Authorization: Bearer TOKEN_PACJENTA_A" https://.../storage/v1/object/authenticated/medical-scans/scan_pacjenta_B.pdf` → **HTTP 403** |

---

## 1.3 Decyzje i uzasadnienia

Na podstawie przeprowadzonego audytu bezpieczeństwa interfejsów API według standardu **OWASP API Security Top 10 (2023)** wdrożono następujące decyzje architektoniczne i zabezpieczenia:

1. **Włączenie Row Level Security (RLS) na wszystkich tabelach bazy danych (OWASP API1 BOLA & API8 Security Misconfiguration):**
   - **Opis:** W schemacie bazy danych PostgreSQL uruchomiono rygorystyczne zasady RLS (`ALTER TABLE public.<tabela> ENABLE ROW LEVEL SECURITY;`) dla 100% tabel (`profiles`, `clinics`, `doctor_patients`, `appointments`, `medical_records`, `prescriptions`, `medical_files`, `audit_logs`).
   - **Źródło & Weryfikacja:** Dokumentacja Supabase Security Advisor oraz plik zdefiniowanych polityk [04-polityki.sql](file:///C:/Users/2paci/StudioProjects/MobilePatient1/docs/baza%20danych/04-polityki.sql).

2. **Pobieranie identyfikatora użytkownika wyłącznie z tokenu cryptographic JWT (`auth.uid()`) (OWASP API1 BOLA):**
   - **Opis:** Aplikacja kliencka ani zapytania API nie przekazują tożsamości użytkownika jako zaufanego parametru żądania HTTP. Każda reguła dostępowa w bazie sprawdza tożsamość na podstawie zweryfikowanego cyfrowo tokenu JWT w zmiennej sesyjnej `auth.uid()`.
   - **Źródło & Weryfikacja:** Zapytania SQL RLS używające wyrażeń `auth.uid() = id` lub `auth.uid() = patient_id`.

3. **Jawny podział uprawnień ról i kontrole dostępu na poziomie funkcji (OWASP API5 Function Level Access Control):**
   - **Opis:** Funkcjonalności medyczne (wystawianie e-recept, dodawanie wpisów w kartach zdrowia pacjentów) zostały zarezerwowane wyłącznie dla lekarzy w zweryfikowanej relacji z pacjentem (`doctor_patients`). Dodatkowo funkcje administracyjne (zarządzanie rolami, dostęp do `/audit_logs`) weryfikowane są funkcją PL/pgSQL `public.is_admin()`.
   - **Źródło & Weryfikacja:** Definicje funkcji `is_admin()` i polityki `FOR INSERT WITH CHECK (doctor_id = auth.uid())`.

4. **Zapobieganie masowemu przypisaniu pól (OWASP API3 Mass Assignment & Excessive Data Exposure):**
   - **Opis:** Aplikacja mobilna stosuje dedykowane, ściśle wytypowane klasy DTO w języku Kotlin (`ProfileDto`, `AppointmentDto`, `MedicalRecordDto`), co uniemożliwia przesłanie lub nadpisanie pól niedozwolonych (np. zmiana własnej roli). Ponadto z bazy danych pobierane są wyłącznie niezbędne kolumny.
   - **Źródło & Weryfikacja:** Klasy DTO w pakiecie `pl.polsl.mobilepatient.data.dto.*`.

5. **Bezpieczne przechowywanie tokenów sesji na urządzeniu mobilnym (OWASP API2 Broken Authentication):**
   - **Opis:** Tokeny JWT autoryzujące zapytania API nie są przechowywane w czystym tekście. Użyto dedykowanej klasy `EncryptedSessionManager` wykorzystującej `EncryptedSharedPreferences` sprzętowo chronione przez Android Keystore (AES-256-GCM / AES-256-SIV).
   - **Źródło & Weryfikacja:** Implementacja w [EncryptedSessionManager.kt](file:///C:/Users/2paci/StudioProjects/MobilePatient1/app/src/main/java/pl/polsl/mobilepatient/data/security/EncryptedSessionManager.kt).
