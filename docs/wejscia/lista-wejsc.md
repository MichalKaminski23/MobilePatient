# Lista wejść aplikacji — MobilnyPacjent (Przygotowanie do Zajęć 9 / K3)

Krótkie zestawienie wszystkich punktów wejścia do aplikacji (deep linki, schematy URL, `WebView`, komponenty z manifestu i pickery) do audytu na Zajęciach 9.

---

## 1. Deep linki i schematy URL

| Schemat / URL | Gdzie w kodzie | Co robi | Stan obecny (po poprawkach Z9 K1) |
| --- | --- | --- | --- |
| `medapp://patient/<uuid>` (`ACTION_VIEW`, `DEFAULT`, `BROWSABLE`) | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L57-L66), [MainActivity.kt](../../app/src/main/java/pl/polsl/mobilepatient/MainActivity.kt#L16-L44), [InputValidator.kt](../../app/src/main/java/pl/polsl/mobilepatient/data/security/InputValidator.kt#L27-L38), [MobilePatientApp.kt](../../app/src/main/java/pl/polsl/mobilepatient/MobilePatientApp.kt#L42-L150) | Pobiera zweryfikowany `<uuid>` z URI i przekazuje jako `initialTargetPatientId` do `DoctorDashboardScreen` (tylko po zalogowaniu jako `doctor`). | Walidacja ścisłego UUID bez query/fragmentu, aktualizacja stanu w `onNewIntent()`, dodatkowa kontrola UUID w `DoctorViewModel.kt`. Do potwierdzenia testem `adb` na `release` (K2). |

---

## 2. Komponenty `WebView`

W aplikacji są **2 ekrany z `WebView`**. Żaden z nich nie używa `addJavascriptInterface` ani `evaluateJavascript`.

| Ekran | Plik | Źródło treści | Ustawienia bezpieczeństwa | Stan obecny (po poprawkach Z9 K1) |
| --- | --- | --- | --- | --- |
| **Mapa placówek** | [ClinicsMapScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/map/ClinicsMapScreen.kt#L264-L329) | Zewnętrzny URL `https://www.openstreetmap.org/export/embed.html?...` | `javaScriptEnabled = true` (wymagane przez OSM), `allowFileAccess = false`, `allowContentAccess = false`, `MIXED_CONTENT_NEVER_ALLOW`, `setGeolocationEnabled(false)`, whitelist hostów (`openstreetmap.org`, `www.openstreetmap.org`), `onReceivedSslError -> cancel()`. | Dodano walidację `isFinite()` i zakresu `lat`/`lng` (`InputValidator.sanitizeCoordinates`) przed zbudowaniem `embedUrl` i `geo:`. |
| **Regulamin i RODO** | [TermsAndPrivacyScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/legal/TermsAndPrivacyScreen.kt#L156-L222) | Lokalny plik `file:///android_asset/legal/regulamin_rodo.html` | `javaScriptEnabled = false`, `domStorageEnabled = false`, `allowFileAccess = false`, `allowContentAccess = false`, `MIXED_CONTENT_NEVER_ALLOW`, `shouldOverrideUrlLoading` blokuje wszystko poza `file:///android_asset/`, `onReceivedSslError -> cancel()`. | Wyłączono zbędny JS i DOM Storage (dokument jest czystym HTML/CSS). |

---

## 3. Komponenty IPC, intenty i wejścia plików

| Element | Gdzie w kodzie | Konfiguracja | Uwagi |
| --- | --- | --- | --- |
| **MainActivity** | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L47-L67) | `exported="true"` (wymagane przez `LAUNCHER` i deep link `medapp://`). | Jedyna eksportowana aktywność w aplikacji. |
| **AppointmentReminderReceiver** | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L69-L71), [AppointmentReminderReceiver.kt](../../app/src/main/java/pl/polsl/mobilepatient/notifications/AppointmentReminderReceiver.kt) | `exported="false"` (niedostępny dla obcych aplikacji). | Odbiera wyłącznie lokalne alarmy `AlarmManager`. |
| **Komponenty bibliotek (scalony manifest `release`)** | `merged_manifest/release/.../AndroidManifest.xml` | `InitializationProvider` (`exported="false"`), `ProfileInstallReceiver` (`permission="android.permission.DUMP"`). | Brak niechronionych komponentów wstrzykniętych przez SDK. |
| **PendingIntent (powiadomienia)** | [NotificationHelper.kt](../../app/src/main/java/pl/polsl/mobilepatient/notifications/NotificationHelper.kt#L69-L263) | Jawne intenty (`MainActivity`, `AppointmentReminderReceiver`) z flagą `FLAG_IMMUTABLE`. | Brak niejawnych i mutowalnych `PendingIntent`. |
| **Pickery plików / zdjęć** | [PatientScansScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/patient/scans/PatientScansScreen.kt#L91-L124), [DoctorPatientScansScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/doctor/scans/DoctorPatientScansScreen.kt#L101-L134), [DocumentUploadDialog.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/patient/scans/DocumentUploadDialog.kt#L455-L590) | `PickVisualMedia`, `GetContent`, `TakePicturePreview` + `readStreamBounded(10 MB)`, weryfikacja magic bytes i sanityzacja nazwy (bez `..`, limit 100 znaków). | Walidacja wykonywana przed wysłaniem i powtarzana w repozytoriach oraz buckecie Storage. |
| **Intenty wychodzące** | [ClinicsMapScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/map/ClinicsMapScreen.kt#L680-L704), [SettingsScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/settings/SettingsScreen.kt#L635-L639) | `ACTION_DIAL` (`tel:` z białą listą znaków), `ACTION_VIEW` (`geo:` ze zwalidowanymi współrzędnymi), `ACTION_APPLICATION_DETAILS_SETTINGS`. | Usunięto ryzyko złośliwych znaków w `tel:` i nieprawidłowych współrzędnych. |
| **Service / ContentProvider / SQLite / Clipboard** | — | **Brak w aplikacji.** | — |

---

## 4. Pozostałe testy dynamiczne (Z9 K2 — build `release`)

Szczegółowa tabela scenariuszy i gotowe polecenia `adb` znajdują się w [raport-wejscia.md](raport-wejscia.md#12-wrogie-dane--scenariusze-testowe).
