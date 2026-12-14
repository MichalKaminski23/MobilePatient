# Lista wejść aplikacji — MobilnyPacjent (Przygotowanie do Zajęć 9 / K3)

Krótkie zestawienie wszystkich punktów wejścia do aplikacji (deep linki, schematy URL, `WebView`, komponenty z manifestu i pickery) do audytu na Zajęciach 9.

---

## 1. Deep linki i schematy URL

| Schemat / URL | Gdzie w kodzie | Co robi | Stan obecny / uwagi na Z9 |
| --- | --- | --- | --- |
| `medapp://patient/<id>` (`ACTION_VIEW`, `DEFAULT`, `BROWSABLE`) | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L57-L66), [MainActivity.kt](../../app/src/main/java/pl/polsl/mobilepatient/MainActivity.kt#L22-L44), [MobilePatientApp.kt](../../app/src/main/java/pl/polsl/mobilepatient/MobilePatientApp.kt#L42-L150) | Pobiera `<id>` z URI i przekazuje jako `initialTargetPatientId` do `DoctorDashboardScreen` (tylko po zalogowaniu jako `doctor`). | Brak walidacji formatu UUID dla `<id>`, brak obsługi `onNewIntent` (nie aktualizuje stanu Compose przy uruchomionej aplikacji), niestandardowy schemat `medapp://` zamiast zweryfikowanego App Link (`https://`). Do przetestowania przez `adb shell am start`. |

---

## 2. Komponenty `WebView`

W aplikacji są **2 ekrany z `WebView`**. Żaden z nich nie używa `addJavascriptInterface` ani `evaluateJavascript`.

| Ekran | Plik | Źródło treści | Ustawienia bezpieczeństwa | Uwagi na Z9 |
| --- | --- | --- | --- | --- |
| **Mapa placówek** | [ClinicsMapScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/map/ClinicsMapScreen.kt#L276-L330) | Zewnętrzny URL `https://www.openstreetmap.org/export/embed.html?...` | `javaScriptEnabled = true`, `allowFileAccess = false`, `allowContentAccess = false`, `MIXED_CONTENT_NEVER_ALLOW`, `setGeolocationEnabled(false)`, whitelist hostów (`openstreetmap.org`, `www.openstreetmap.org`), `onReceivedSslError -> cancel()`. | Sprawdzić walidację współrzędnych (`lat`/`lng`) w URL oraz blokadę przekierowań na obce domeny / schematy (`javascript:`, `intent://`). |
| **Regulamin i RODO** | [TermsAndPrivacyScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/legal/TermsAndPrivacyScreen.kt#L156-L224) | Lokalny plik `file:///android_asset/legal/regulamin_rodo.html` | `javaScriptEnabled = true`, `allowFileAccess = false`, `allowContentAccess = false`, `MIXED_CONTENT_NEVER_ALLOW`, `shouldOverrideUrlLoading` blokuje wszystko poza `file:///android_asset/`, `onReceivedSslError -> cancel()`. | Zweryfikować, czy `javaScriptEnabled` jest potrzebne dla statycznego HTML (jeśli nie — wyłączyć na Z9) i przetestować brak dostępu do plików poza `assets`. |

---

## 3. Komponenty IPC, intenty i wejścia plików

| Element | Gdzie w kodzie | Konfiguracja | Uwagi |
| --- | --- | --- | --- |
| **MainActivity** | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L47-L67) | `exported="true"` (wymagane przez `LAUNCHER` i deep link `medapp://`). | Jedyna eksportowana aktywność w aplikacji. |
| **AppointmentReminderReceiver** | [AndroidManifest.xml](../../app/src/main/AndroidManifest.xml#L69-L71), [AppointmentReminderReceiver.kt](../../app/src/main/java/pl/polsl/mobilepatient/notifications/AppointmentReminderReceiver.kt) | `exported="false"` (niedostępny dla obcych aplikacji). | Odbiera wyłącznie lokalne alarmy `AlarmManager`. |
| **PendingIntent (powiadomienia)** | [NotificationHelper.kt](../../app/src/main/java/pl/polsl/mobilepatient/notifications/NotificationHelper.kt#L69-L263) | Jawne intenty (`MainActivity`, `AppointmentReminderReceiver`) z flagą `FLAG_IMMUTABLE`. | Brak niejawnych i mutowalnych `PendingIntent`. |
| **Pickery plików / zdjęć** | [PatientScansScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/patient/scans/PatientScansScreen.kt#L91-L124), [DoctorPatientScansScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/doctor/scans/DoctorPatientScansScreen.kt#L101-L134), [SettingsScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/settings/SettingsScreen.kt#L161) | `PickVisualMedia`, `GetContent`, `TakePicturePreview` (walidacja 10 MB i MIME po stronie klienta oraz bucketu Storage). | Sprawdzić obsługę nietypowych nazw plików i uszkodzonych plików wejściowych. |
| **Intenty wychodzące** | [ClinicsMapScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/map/ClinicsMapScreen.kt#L686-L699), [SettingsScreen.kt](../../app/src/main/java/pl/polsl/mobilepatient/ui/settings/SettingsScreen.kt#L635-L639) | `ACTION_DIAL` (`tel:`), `ACTION_VIEW` (mapa), `ACTION_APPLICATION_DETAILS_SETTINGS`. | Sprawdzić sanityzację numeru telefonu / URI przed wywołaniem `startActivity`. |
| **Service / ContentProvider** | — | **Brak w aplikacji.** | — |

---

## 4. Co przetestujemy na Zajęciach 9

1. **Deep link `medapp://patient/...`** — wywołanie przez `adb shell am start` bez zalogowania, na koncie pacjenta oraz z niepoprawnym/złośliwym ID (nie-UUID, path traversal) + dodanie walidacji UUID i obsługi `onNewIntent`.
2. **Oba `WebView`** — sprawdzenie, czy można wyłączyć `javaScriptEnabled` w `TermsAndPrivacyScreen.kt`, oraz testy blokady `file://`, `javascript:` i obcych domen.
3. **Wejścia z formularzy i pickerów** — weryfikacja długości/formatu pól i obsługi błędnych plików.
