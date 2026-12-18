# Checklista OWASP MASVS — MobilnyPacjent (Półmetek · Zajęcia 3–7 + Z8)

Zestawienie spełnienia wymagań **OWASP MASVS** dla obszarów zrealizowanych na zajęciach 3–7 (`PLATFORM`, `STORAGE`, `CRYPTO`, `AUTH`, `NETWORK`) wraz ze statusem i odniesieniem do konkretnych dowodów w kodzie i raportach.

---

## 1. MASVS-PLATFORM (Zajęcia 3 · częściowo Z9)

| Wymaganie MASVS | Opis kontrolny | Status | Dowód |
| --- | --- | :---: | --- |
| **MASVS-PLATFORM-1** | Zasada minimalnych uprawnień; usunięcie zbędnych uprawnień wstrzykiwanych przez biblioteki | **Spełnione** | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L12-L33) (`tools:node="remove"` dla `READ_PHONE_STATE`, `READ/WRITE_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`, `ACCESS_FINE_LOCATION`, `USE_FINGERPRINT`), [Uprawnienia.md](../uprawnienia/Uprawnienia.md), [merged_manifest.png](../zrzuty%20ekranu/merged_manifest.png) |
| **MASVS-PLATFORM-1** | Obsługa odmowy i cofnięcia uprawnień runtime (`CAMERA`, `POST_NOTIFICATIONS`) bez awarii (graceful degradation) | **Spełnione** | [Uprawnienia.md](../uprawnienia/Uprawnienia.md), [odmowa.png](../zrzuty%20ekranu/odmowa.png), [akceptacja.png](../zrzuty%20ekranu/akceptacja.png) |
| **MASVS-PLATFORM-1** | Ograniczenie eksportowanych komponentów IPC (`android:exported`) | **Spełnione** | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L46-L66) (`exported="true"` wyłącznie dla `MainActivity`, `AppointmentReminderReceiver` ma `exported="false"`) |
| **MASVS-PLATFORM-1** | Bezpieczna obsługa deep linków (`medapp://patient/...`) — weryfikacja sesji, roli i formatu wejścia | **Spełnione** *(Z9)* | [InputValidator.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/InputValidator.kt), [MainActivity.kt](../../app/src/main/java/pl/polsl/mobilepatient/MainActivity.kt#L16-L44), [DoctorViewModel.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/doctor/DoctorViewModel.kt#L60-L68), [raport-wejscia.md](../wejscia/raport-wejscia.md) (**10/10 PASS** na `release`) |
| **MASVS-PLATFORM-2** | Bezpieczna konfiguracja `WebView` (blokada `file://`, mixed content, błędów SSL, whitelist domen, wyłączony zbędny JS) | **Spełnione** *(Z9)* | [TermsAndPrivacyScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/legal/TermsAndPrivacyScreen.kt#L156-L222) (`javaScriptEnabled=false`), [ClinicsMapScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/map/ClinicsMapScreen.kt#L264-L329), [raport-wejscia.md](../wejscia/raport-wejscia.md) |
| **MASVS-PLATFORM-3** | Ochrona UI przed zrzutami ekranu i podglądem w przełączniku zadań (`FLAG_SECURE`) | **Spełnione** | [MainActivity.kt](../../app/src/main/java/pl/polsl/mobilepatient/MainActivity.kt#L17-L20), [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L47) (`excludeFromRecents="true"`), [raport-po.md](../storage/raport-po.md) |

---

## 2. MASVS-STORAGE (Zajęcia 4)

| Wymaganie MASVS | Opis kontrolny | Status | Dowód |
| --- | --- | :---: | --- |
| **MASVS-STORAGE-1** | Szyfrowane przechowywanie wrażliwych danych lokalnych (tokeny JWT) z kluczami w Android Keystore | **Spełnione** | [EncryptedSessionManager.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/EncryptedSessionManager.kt#L24-L45), [raport-po.md](../storage/raport-po.md) |
| **MASVS-STORAGE-1** | Minimalizacja przechowywania danych medycznych lokalnie („Zero Local Storage” — brak lokalnej bazy SQLite/Room) | **Spełnione** | [inwentaryzacja.md](../storage/inwentaryzacja.md), [decyzje.md](../storage/decyzje.md), [raport-po.md](../storage/raport-po.md) |
| **MASVS-STORAGE-2** | Blokada kopii zapasowych (`allowBackup="false"`, `backup_rules.xml`, `data_extraction_rules.xml`) | **Spełnione** | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L36-L38), [raport-po.md](../storage/raport-po.md) |
| **MASVS-STORAGE-2** | Brak wycieków tokenów, haseł i danych medycznych w logach systemowych (`Logcat`) | **Spełnione** | Brak wywołań `android.util.Log` w `app/src/main`, brak pluginu Ktor `Logging`, [raport-po.md](../storage/raport-po.md), [raport-siec.md](../siec/raport-siec.md) |
| **MASVS-STORAGE-2** | Czyszczenie pamięci podręcznej i danych sesyjnych po wylogowaniu | **Spełnione** | [AuthRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/AuthRepository.kt#L125-L157), [polityka-sesji.md](../storage/polityka-sesji.md) |
| **MASVS-STORAGE-2** | Brak wrażliwych danych medycznych w powiadomieniach na ekranie blokady | **Częściowo (audyt Z12)** | [NotificationHelper.kt](../../app/src/main/java/pl/polsl/mobilepatient/notifications/NotificationHelper.kt#L41-L111) (`VISIBILITY_PRIVATE` + `setPublicVersion`); formalny test na ekranie blokady w Z12 |

---

## 3. MASVS-CRYPTO (Zajęcia 5)

| Wymaganie MASVS | Opis kontrolny | Status | Dowód |
| --- | --- | :---: | --- |
| **MASVS-CRYPTO-1** | Stosowanie nowoczesnych, uwierzytelnionych algorytmów szyfrowania (AEAD: AES-256-GCM, AES-256-SIV; TLS 1.2+/1.3; brak ECB/MD5/SHA-1/DES) | **Spełnione** | [EncryptedSessionManager.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/EncryptedSessionManager.kt), [raport-krypto-mvp.md](../krypto/raport-krypto-mvp.md) |
| **MASVS-CRYPTO-1** | Bezpieczne haszowanie haseł po stronie serwera (Argon2id/bcrypt z unikalną solą przez Supabase Auth) | **Spełnione** | [AuthRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/AuthRepository.kt#L19-L22), [raport-krypto-mvp.md](../krypto/raport-krypto-mvp.md) |
| **MASVS-CRYPTO-2** | Zarządzanie kluczami przez sprzętowy Android Keystore (`MasterKey`) bez hardcoded kluczy w kodzie | **Spełnione** | [EncryptedSessionManager.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/EncryptedSessionManager.kt), [raport-krypto-mvp.md](../krypto/raport-krypto-mvp.md) |
| **MASVS-CRYPTO-2** | Kryptograficznie bezpieczna losowość (`SecureRandom` / Android Keystore) i brak powtarzania IV/nonce | **Spełnione** | [raport-krypto-mvp.md](../krypto/raport-krypto-mvp.md) |

---

## 4. MASVS-AUTH (Zajęcia 6 · rozszerzone w Z8)

| Wymaganie MASVS | Opis kontrolny | Status | Dowód |
| --- | --- | :---: | --- |
| **MASVS-AUTH-1** | Uwierzytelnianie oparte na podpisanych tokenach JWT (1h) + automatyczne odświeżanie i unieważnianie sesji po stronie serwera | **Spełnione** | [AuthRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/AuthRepository.kt), [raport-sesje.md](../sesje/raport-sesje.md) |
| **MASVS-AUTH-1** | Automatyczne wylogowanie po bezczynności (15 min), zdalne wylogowanie ze wszystkich urządzeń (`GLOBAL`) oraz walidacja sesji na `ON_RESUME` | **Spełnione** | [SessionTimeoutManager.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/SessionTimeoutManager.kt), [MobilePatientApp.kt](../../app/src/main/java/pl/polsl/mobilepatient/MobilePatientApp.kt#L63-L101), [SettingsScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/settings/SettingsScreen.kt) |
| **MASVS-AUTH-2** | Silna biometria (`BIOMETRIC_STRONG` / Class 3) jako lokalne odblokowanie sesji | **Spełnione** *(docelowo `CryptoObject`)* | [BiometricAuthManager.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/BiometricAuthManager.kt#L26), [raport-sesje.md](../sesje/raport-sesje.md) |
| **MASVS-AUTH-3** | Ponowne uwierzytelnienie przy operacji wrażliwej (zmiana hasła wymaga podania aktualnego hasła) | **Spełnione** | [UserRepository.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/repository/UserRepository.kt#L73-L109), [ChangePasswordDialog.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/components/ChangePasswordDialog.kt) |
| **MASVS-AUTH / OWASP API1, API3, API5** | Serwerowa kontrola dostępu oparta na rolach i właścicielu (RLS, triggery `BEFORE UPDATE`, izolacja Storage, RPC o minimalnych polach) | **Spełnione** | [02-funkcje.sql](../baza%20danych/02-funkcje.sql), [04-polityki.sql](../baza%20danych/04-polityki.sql), [raport-api.md](../api/raport-api.md), [wyniki-k2.md](../api/wyniki-k2.md) (**10/10 PASS** na żywej bazie Supabase, **0 błędów `ERROR`** w Security Advisor) |

---

## 5. MASVS-NETWORK (Zajęcia 7)

| Wymaganie MASVS | Opis kontrolny | Status | Dowód |
| --- | --- | :---: | --- |
| **MASVS-NETWORK-1** | Globalna blokada nieszyfrowanego ruchu HTTP (`cleartextTrafficPermitted="false"`) i zaufanie wyłącznie dla systemowych CA w `release` | **Spełnione** | [network_security_config.xml](../../app/src/main/res/xml/network_security_config.xml#L3-L7), [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L42), [raport-siec.md](../siec/raport-siec.md) |
| **MASVS-NETWORK-2** | Certificate Pinning dla domeny backendu (`supabase.co`) wraz z pinami zapasowymi (GTS WE1/Root R4 + Let's Encrypt YR1/ISRG Root X1) | **Spełnione** | [network_security_config.xml](../../app/src/main/res/xml/network_security_config.xml#L9-L18), [raport-siec.md](../siec/raport-siec.md) |
| **MASVS-NETWORK-1** | Separacja `debug` vs `release` (`<debug-overrides>`), brak obcych SDK telemetrycznych, brak tokenów JWT w URL | **Częściowo** | [network_security_config.xml](../../app/src/main/res/xml/network_security_config.xml#L20-L25), [raport-siec.md](../siec/raport-siec.md) — otwarty drobny temat przejścia z `Signed URL` (`?token=`) na autoryzowany `ImageLoader` Coil |
