# Lista zależności — MobilnyPacjent (Przygotowanie do Zajęć 10 · K3)

Zestawienie wszystkich bezpośrednich oraz kluczowych przechodnich zależności aplikacji **MobilnyPacjent** (stan na **2026-12-18**), wygenerowane na podstawie [libs.versions.toml](../../gradle/libs.versions.toml), [app/build.gradle.kts](../../app/build.gradle.kts) oraz pełnego drzewa konfiguracji `releaseRuntimeClasspath` ([release-dependencies.txt](release-dependencies.txt)).

- **Wariant produkcyjny (`releaseRuntimeClasspath`):** 20 zależności bezpośrednich (w tym 2 BOM-y), **224 unikalne artefakty** po rozwiązaniu grafu.
- **SDK i kompilacja:** `compileSdk = 37.1`, `targetSdk = 37`, `minSdk = 28`, Java 17, AGP `9.3.3`, Kotlin `2.4.21`.

---

## 1. Wtyczki Gradle (`[plugins]`)

| Wtyczka | ID | Wersja | Zastosowanie |
| --- | --- | :---: | --- |
| Android Gradle Plugin | `com.android.application` | `9.3.3` | Budowanie i pakowanie aplikacji Android |
| Kotlin Compose Compiler | `org.jetbrains.kotlin.plugin.compose` | `2.4.21` | Kompilacja Jetpack Compose |
| Kotlin Serialization | `org.jetbrains.kotlin.plugin.serialization` | `2.4.21` | Serializacja DTO (Supabase / PostgREST) |

---

## 2. Zależności bezpośrednie — produkcyjne (`implementation`)

| Grupa i artefakt | Wersja w projekcie | Źródło wersji | Rola w aplikacji | Uwagi (Z10 Supply Chain) |
| --- | :---: | :---: | --- | --- |
| `org.jetbrains.kotlin:kotlin-stdlib` | `2.4.21` | plugin Kotlin | Biblioteka standardowa Kotlin | Aktualna |
| `androidx.compose:compose-bom` | `2026.09.00` | `libs.versions.toml` | BOM dla bibliotek Jetpack Compose | Aktualny |
| `androidx.compose.ui:ui` | `1.12.1` | Compose BOM | Podstawowy silnik UI Compose | Aktualna |
| `androidx.compose.ui:ui-graphics` | `1.12.1` | Compose BOM | Grafika wektorowa i bitmapy Compose | Aktualna |
| `androidx.compose.ui:ui-tooling-preview` | `1.12.1` | Compose BOM | Adnotacje `@Preview` | Aktualna |
| `androidx.compose.material3:material3` | `1.4.0` | Compose BOM | Komponenty Material Design 3 | Aktualna |
| `androidx.compose.material:material-icons-extended` | `1.7.8` | Compose BOM | Rozszerzony zestaw ikon Material | Warto rozważyć R8/shrinking (duży rozmiar APK ~61 MB) |
| `androidx.activity:activity-compose` | `1.13.0` | `libs.versions.toml` | Integracja `ComponentActivity` z Compose | Aktualna |
| `androidx.core:core-ktx` | `1.19.1` | `libs.versions.toml` | Rozszerzenia Kotlin dla Android SDK | Aktualna |
| `androidx.lifecycle:lifecycle-runtime-ktx` | `2.11.0` | `libs.versions.toml` | Cykl życia i korutyny (`ON_RESUME` sesji) | Aktualna |
| `androidx.lifecycle:lifecycle-viewmodel-compose` | `2.11.0` | `libs.versions.toml` | Integracja `ViewModel` w Compose | Aktualna |
| `androidx.navigation:navigation-compose` | `2.10.2` | `libs.versions.toml` | Nawigacja między ekranami | Aktualna |
| `io.github.jan-tennert.supabase:bom` | `3.8.0` | `libs.versions.toml` | BOM dla SDK Supabase Kotlin | Aktualny |
| `io.github.jan-tennert.supabase:postgrest-kt` | `3.8.0` | Supabase BOM | Klient PostgREST (baza danych / RPC) | Aktualna |
| `io.github.jan-tennert.supabase:auth-kt` | `3.8.0` | Supabase BOM | Klient GoTrue (logowanie, sesje JWT) | Aktualna |
| `io.github.jan-tennert.supabase:storage-kt` | `3.8.0` | Supabase BOM | Klient Storage (prywatne skany medyczne) | Aktualna |
| `io.ktor:ktor-client-android` | `3.6.1` | `libs.versions.toml` | Silnik HTTP dla Supabase (`HttpsURLConnection`) | Aktualna (bez pluginu `Logging`) |
| `androidx.security:security-crypto` | `1.1.0` | `libs.versions.toml` | `EncryptedSharedPreferences` + `MasterKey` | **Wycofana (deprecated)** w Jetpack Security; ciągnie `tink-android:1.8.0` (do audytu Z10) |
| `androidx.biometric:biometric` | `1.2.0-alpha05` | `libs.versions.toml` | Biometria (`BIOMETRIC_STRONG`) | **Wersja `alpha`** — dostępna stabilna **`1.4.0`** (do aktualizacji w Z10) |
| `io.coil-kt:coil-compose` | `2.7.0` | `libs.versions.toml` | Ładowanie podglądów obrazów / avatarów | Najnowsza z linii 2.x; ciągnie `okhttp:4.12.0` |

---

## 3. Zależności testowe i deweloperskie (`testImplementation` / `androidTestImplementation` / `debugImplementation`)

| Zakres | Grupa i artefakt | Wersja | Rola |
| --- | --- | :---: | --- |
| `testImplementation` | `junit:junit` | `4.13.2` | Testy jednostkowe JVM |
| `testImplementation` | `org.jetbrains.kotlinx:kotlinx-coroutines-test` | `1.11.0` | Testowanie korutyn |
| `androidTestImplementation` | `androidx.test.ext:junit` | `1.3.0` | Testy instrumentalne JUnit |
| `androidTestImplementation` | `androidx.test.espresso:espresso-core` | `3.7.0` | Testy instrumentalne UI |
| `androidTestImplementation` | `androidx.compose.ui:ui-test-junit4` | `1.12.1` (BOM) | Testy UI Compose |
| `debugImplementation` | `androidx.compose.ui:ui-tooling` | `1.12.1` (BOM) | Podgląd UI w Android Studio (`debug`) |
| `debugImplementation` | `androidx.compose.ui:ui-test-manifest` | `1.12.1` (BOM) | Manifest testowy (`debug`) |

---

## 4. Wybrane kluczowe zależności przechodnie (z `releaseRuntimeClasspath`)

Pełne drzewo 224 artefaktów zapisano w [release-dependencies.txt](release-dependencies.txt). Poniżej kluczowe biblioteki istotne z perspektywy bezpieczeństwa i łańcucha dostaw:

| Artefakt przechodni | Rozwiązana wersja | Skąd pochodzi | Uwagi bezpieczeństwa (Z10) |
| --- | :---: | --- | --- |
| `com.google.crypto.tink:tink-android` | `1.8.0` | `androidx.security:security-crypto:1.1.0` | Starsza wersja (dostępna stabilna **`1.24.0`**) |
| `com.squareup.okhttp3:okhttp` | `4.12.0` | `io.coil-kt:coil-compose:2.7.0` | Stabilna linia 4.x (dostępna linia **`5.5.1`**) |
| `dev.whyoleg.cryptography:cryptography-*` | `0.6.0` | `supabase-kt` / `auth-kt` | Biblioteka kryptograficzna KMP (wersja przed `1.0`) |
| `org.jetbrains.kotlinx:kotlinx-serialization-json` | `1.11.0` | `supabase-kt` / `ktor` | Parser JSON |
| `androidx.startup:startup-runtime` | `1.2.0` | `supabase-kt` / `lifecycle` | Dodaje `InitializationProvider` (`exported="false"`) |
| `androidx.profileinstaller:profileinstaller` | `1.4.0` | `androidx.compose` | Dodaje `ProfileInstallReceiver` (`permission="DUMP"`) |

---

## 5. Nieużywane wpisy w `gradle/libs.versions.toml` (kandydaci do usunięcia w Z10)

Poniższe biblioteki są zadeklarowane w [libs.versions.toml](../../gradle/libs.versions.toml), ale **nie są dołączone** w [app/build.gradle.kts](../../app/build.gradle.kts) (nie trafiają do APK `release` — pozostałość po wcześniejszej koncepcji map Google przed przejściem na OpenStreetMap):

- `com.google.maps.android:maps-compose:9.0.1`
- `com.google.android.gms:play-services-maps:20.1.0`
- `com.google.android.gms:play-services-location:21.4.0`
