# Otwarte problemy — MobilnyPacjent (Półmetek · Zajęcia 8)

Lista nierozwiązanych lub wymagających końcowej weryfikacji zagadnień bezpieczeństwa z przypisanym priorytetem, osobą odpowiedzialną oraz terminem (kryterium Półmetka z Wykładu 8, slajd 2).

---

## Lista otwartych problemów

| ID | Problem / luka | Powiązanie (T / MASVS / OWASP) | Priorytet | Osoba odpowiedzialna | Termin | Kryterium zamknięcia (jak udowodnimy) |
| --- | --- | --- | :---: | --- | :---: | --- |
| **OP-01** | **Walidacja i zabezpieczenie deep linku `medapp://patient/...` przed nieautoryzowanym wywołaniem** | T08 / MASVS-PLATFORM-1, MASVS-AUTH | **Wysoki** | Michał Kamiński | Zajęcia 9 | Walidacja UUID w `MainActivity.kt`, wymóg aktywnej sesji i roli `doctor` przed otwarciem karty pacjenta, test negatywny przez `adb shell am start -d "medapp://patient/..."` bez logowania oraz na koncie pacjenta. |
| **OP-02** | **Pełny audyt wejść aplikacji i komponentów `WebView` (K3 -> Z9)** | T09 / MASVS-PLATFORM-2 | **Średni** | Michał Kamiński | Zajęcia 9 | Inwentaryzacja wszystkich wejść (`AndroidManifest.xml`, `ClinicsMapScreen.kt`, `TermsAndPrivacyScreen.kt`, pola tekstowe), testy negatywne przekierowań, schematów `javascript:`/`file://` i walidacja wejść. |
| **OP-03** | **Weryfikacja limitu `max_rows` PostgREST i (w planie Pro) `auth_leaked_password_protection`** | T14 / OWASP API4, API9 | **Niski** | Patryk Czakon | Zajęcia 10 | Potwierdzenie konfiguracji `max_rows` w panelu PostgREST; przeniesienie funkcji do schematu `private` wdrożone w Supabase (0 błędów `ERROR`, 0 ostrzeżeń `0028` dla `anon`). |
| **OP-04** | **Konfiguracja produkcyjnego podpisu i włączenie R8 dla wariantu `release`** | MASVS-RESILIENCE / Build Półmetka | **Średni** | Patryk Czakon | Zajęcia 10–11 | Zastąpienie `signingConfigs.getByName("debug")` w `app/build.gradle.kts:47` kluczem wydania (poza repozytorium), włączenie R8 (`optimization { enable = true }`) oraz ręczny test negatywny z proxy MitM na podpisanym APK `release`. |
| **OP-05** | **Przejście z `createSignedUrl` (`?token=` w URL) na autoryzowany `ImageLoader` (Coil z nagłówkiem `Bearer`)** | MASVS-NETWORK-1 / Z7 | **Niski** | Michał Kamiński | Zajęcia 10 | Podglądy skanów w `PatientScansScreen` i `DoctorPatientScansScreen` ładowane przez `Coil` z nagłówkiem `Authorization: Bearer` zamiast tokenu w parametrze zapytania URL. |
| **OP-06** | **Powiązanie biometrii `BiometricPrompt` z kryptograficznym `CryptoObject`** | MASVS-AUTH-2 / Z6 | **Niski** | Michał Kamiński | Zajęcia 11 | Rozszerzenie `BiometricAuthManager.kt` o odblokowanie klucza w Android Keystore za pomocą `BiometricPrompt.CryptoObject` (odporność na obejście callbacku przez hooking). |
| **OP-07** | **Audyt prywatności i test powiadomień na zablokowanym ekranie** | T12 / MASVS-PRIVACY | **Niski** | Michał Kamiński, Patryk Czakon | Zajęcia 12 | Test wyświetlania powiadomienia `NotificationHelper.kt` na zablokowanym ekranie fizycznego urządzenia/emulatora potwierdzający brak danych medycznych i pełna analiza prywatności RODO. |

> **Zamknięte w ramach weryfikacji Z8 (2026-12-14):** Wdrożenie skryptów SQL, automatyczna weryfikacja pełnej Macierzy Autoryzacji K2 (`T03`, `T04`, `T05`, `T06`, `T10`, `T11`) zakończona wynikiem **10/10 PASS** (w tym `HTTP 429 po 30 probach`) w [wyniki-k2.md](../api/wyniki-k2.md) oraz audyt **Supabase Security Advisor** (**0 krytycznych błędów `ERROR`**).

---

## Weryfikacja 4. kryterium Półmetka — Build `release` na urządzeniu

* **Stan kompilacji:** Zweryfikowano pomyślne budowanie `:app:assembleDebug`, testy jednostkowe (`:app:testDebugUnitTest` — 4/4) oraz wariant produkcyjny **`:app:assembleRelease` (`Build finished successfully`)** bez `android:debuggable="true"` i bez wywołań `android.util.Log`.
* **Do pokazania na urządzeniu (demo Półmetka):**
  1. Instalacja i uruchomienie wariantu `release` na urządzeniu/emulatorze.
  2. Demonstracja logowania (Pacjent / Lekarz / Admin), blokady zrzutów ekranu (`FLAG_SECURE`), biometrii, globalnego wylogowania oraz poprawnego działania po zmianach RLS (`get_public_doctors`, `list_assignable_patients`, prywatne skany).
