# Skan MobSF — build `release` (`app-release.apk`, K3 -> Z10)

Jednorazowy skan statyczny wariantu **`release`** aplikacji **MobilnyPacjent** przeprowadzony narzędziem **MobSF** (`opensecurity/mobile-security-framework-mobsf:latest` w Dockerze) **2026-12-18** w ramach przygotowania do Zajęć 10 (K3).

- **Skanowany plik:** `app/build/outputs/apk/release/app-release.apk`
- **MD5 (MobSF hash):** `b53c2d58ca9203fcc8b410290660278c`
- **Security Score (MobSF):** **62 / 100**
- **Podsumowanie kategorii:** `High: 1`, `Warning: 8`, `Info: 2`, `Secure: 2`, `Hotspot: 1`
- **Pełny raport PDF:** [mobsf-raport-release.pdf](mobsf-raport-release.pdf) (surowy scorecard: [mobsf-scorecard.json](mobsf-scorecard.json))

---

## 1. Wynik pozytywny (`Secure`) i potwierdzone kontrole (`Info` / `Hotspot`)

| Kategoria | Znalezisko MobSF | Ocena |
| :---: | --- | --- |
| **Secure** | `Base config is configured to disallow clear text traffic to all domains` | Potwierdza blokadę HTTP (`cleartextTrafficPermitted="false"`). |
| **Secure** | `This application has no privacy trackers` | **0 trackerów reklamowych/analitycznych.** |
| **Info** | `Certificate pinning expires on 2028-01-01` (`supabase.co`, 4 piny SHA-256) | Potwierdza aktywny pinning SPKI dla backendu. |
| **Info** | `The App logs information` — wyłącznie w bibliotekach (`kermit`, `ktor`, `slf4j`) | **0 plików własnych** `pl.polsl.mobilepatient` z logowaniem. |
| **Hotspot** | 2 uprawnienia `dangerous`: `CAMERA`, `POST_NOTIFICATIONS` | Świadome, minimalne uprawnienia uzasadnione w [Uprawnienia.md](../uprawnienia/Uprawnienia.md). |

---

## 2. Znaleziska `High` i `Warning` — wstępny triaż przed Z10

| Poziom | Obszar | Znalezisko MobSF | Wstępna ocena (Z10) |
| :---: | :---: | --- | --- |
| **High** | `certificate` | **Application signed with debug certificate** (`app/build.gradle.kts:47`) | **Prawdziwy problem** (już wpisany jako `OP-04`) — przed publikacją zastąpić `signingConfigs.getByName("debug")` kluczem release + włączyć R8. |
| **Warning** | `manifest` | **`minSdk=28` (Android 9)** — MobSF zaleca `minSdk >= 29` (Android 10+) | **Do decyzji w Z10** (rozważyć podniesienie `minSdk` z 28 do 29). |
| **Warning** | `code` | **App creates temp file** (`ScanPreviewDialog.kt`, `coil/decode/SourceImageSource.java`) | **Do weryfikacji w Z10** — sprawdzić natychmiastowe usuwanie pliku tymczasowego podglądu PDF po zamknięciu dialogu. |
| **Warning** | `manifest` | `ProfileInstallReceiver` (`exported=true`, `permission="android.permission.DUMP"`) | **Świadome / false positive** — komponent `androidx.profileinstaller`, `DUMP` ma poziom `signature|privileged|development`. |
| **Warning** | `network` | `Base config is configured to trust system certificates` | **Świadome** — zaufanie wyłącznie dla CA systemowych (bez CA użytkownika) + pinning SPKI dla `supabase.co`. |
| **Warning** | `code` | `SHA-1 is a weak hash` (`io/ktor/util/CryptoKt__CryptoJvmKt.java`) | **Biblioteka (false positive)** — funkcja pomocnicza Ktor, nieużywana przez kod aplikacji (w Z10 zniknie po włączeniu R8). |
| **Warning** | `code` | `IP Address disclosure` (`whyoleg/cryptography`, `ktor`) | **Biblioteka (false positive)** — kod wewnętrzny bibliotek sieciowych/ASN.1. |
| **Warning** | `code` | `Hardcoded sensitive information` (`ProfileDto`, `LoginUiState`, `BuildConfig`, biblioteki) | **False positive** — heurystyka dopasowana do nazw pól (`password`, `token`, `SUPABASE_ANON_KEY`); klucz `anon` jest publicznym kluczem klienckim zabezpieczonym przez RLS, brak kluczy `service_role`. |
| **Warning** | `secrets` | `This app may contain hardcoded secrets` (stałe krzywych NIST P-256/P-384/P-521, GUID WebSocket RFC 6455 `258EAFA5-...`, nazwy metod Compose) | **False positive** — publiczne stałe kryptograficzne z `tink`/`ktor` i wygenerowane nazwy metod Compose (0 prawdziwych sekretów). |
