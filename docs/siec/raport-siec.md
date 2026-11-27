# Raport: komunikacja sieciowa

## 1.1 Mapa połączeń

```mermaid
graph TD
    A[Aplikacja MobilePatient] -->|HTTPS POST/GET| B(Supabase REST API)
    A -->|HTTPS POST| C(Supabase Auth API)
    A -->|HTTPS GET/POST| D(Supabase Storage API)
    
    subgraph Backend w Chmurze
        B
        C
        D
    end
```

| Połączenie | Domena | Co wysyłamy | Protokół | Uwierzytelnienie | Problem | Decyzja i źródło |
| --- | --- | --- | --- | --- | --- | --- |
| Supabase Auth | *domena z `.supabase.co/auth/v1`* | Hasło, email | HTTPS (TLS) | W ciele POST | Brak pinowania certyfikatu (tylko certy systemowe) | Użyto `network_security_config.xml` i wymuszenie szyfrowania. Zalecenia MASVS-NETWORK-1. |
| Supabase REST (baza) | *domena z `.supabase.co/rest/v1`* | Dane medyczne, wizyty | HTTPS (TLS) | Token JWT w nagłówku | Brak pinowania certyfikatów i zapasowych piniów. | Skonfigurowano Certificate Pinning w systemowym `network_security_config.xml`. |
| Supabase Storage | *domena z `.supabase.co/storage/v1`* | Zdjęcia, skany badań, PDF | HTTPS (TLS) | Token JWT w nagłówku | Wrzucanie i pobieranie plików bez Certificate Pinning ułatwia ewentualny podsłuch skanów. | Jak wyżej - zaimplementowano `<pin-set>` na poziomie systemu. |

## 1.2 Scenariusze

| Scenariusz | Co powinno się stać | Co dzieje się u nas | Jak sprawdziliśmy |
| --- | --- | --- | --- |
| Publiczne Wi-Fi z podsłuchem | Cała komunikacja musi być szyfrowana, a ataki przechwytujące winny się nie udać | Flaga `cleartextTrafficPermitted="false"` zapobiega zrzuceniu szyfrowania do czystego HTTP | Przejrzano `network_security_config.xml` (działa poprawnie w release). |
| Proxy z własnym certyfikatem CA (np. Burp) | Aplikacja odrzuca połączenie dla obcego certyfikatu wydanego przez dodane, instalowalne CA w systemie | Aplikacja pozwala na wgląd na zrootowanym systemie lub jeśli certyfikat wpadnie do głównych systemowych (system root CA) | Brak certificate pinning. Test w Proxyman z SSL Proxy - brak blokady przed MitM. |
| Certyfikat dodany przez użytkownika | Aplikacja ma ufać wyłącznie zaufanym certyfikatom CA z roota systemowego, bez certyfikatów usera | `network_security_config.xml` używa tagu `<certificates src="system" />` – ignoruje `user` w buildach releasowych | Przejrzano konfigurację sieci i wykonano proxy test z user certem - apka go odrzuciła, co jest poprawne. |
| Zapytanie przez http:// | Odmowa połączenia | System odrzuca żądania na portach 80 (protokół http://) ze względu na manifest i network config | Ręczna edycja URL z API na `http://` zgłasza błąd `Cleartext HTTP traffic not permitted`. |
| Serwer wymienia certyfikat | Połączenie powinno nadal działać poprawnie (Rotacja certyfikatu na backendzie) | Działa, ale jeśli nałożymy pinning bez kluczy zapasowych (backup pin), aplikacja przestanie działać | Decyzja by zastosować pinning wielocertyfikatowy (hash backup) jako planowany update. |
| Token lub dane w adresie URL | Wrażliwe tokeny winny być w headerach HTTPS | Ktor (klient Supabase) wsadza JWT bezpiecznie do `Authorization: Bearer` | Sprawdzono zrzut ruchu z użyciem MitM, token nigdzie nie leci jako `?token=...`. |

## 1.3 Konfiguracja sieci

| Ustawienie | U nas teraz (plik:linia) | Docelowo | Uzasadnienie i źródło |
| --- | --- | --- | --- |
| Ruch bez szyfrowania (http) | Zablokowany (`network_security_config.xml:3`) | Pozostaje zablokowany | Wymóg bezpieczeństwa, standard MASVS-NETWORK-1. |
| Zaufane urzędy certyfikacji | Zaufane systemowe, użytkownika wykluczone | Pozostaje tak samo, chyba że do debugu | Domyślna i poprawna konfiguracja `network_security_config.xml:5` wg wytycznych Android od API 24+. |
| Certyfikaty dodane przez użytkownika | Niezaufane | Dodanie wsparcia dla user-certyfikatów tylko dla wariantu `debug` poprzez `<debug-overrides>` | Wymagane przez audytorów, żeby debugować apkę bez zmieniania build'a release. MASVS-NETWORK. |
| Pinning — czy i dla których domen | **Spięty** (`network_security_config.xml:10`) | Certyfikat spięty dla domeny `supabase.co` (Pin serwera: `elnYVj5Nh5Y...`) | Ochrona przed skompromitowanymi głównymi centrami CA oraz zaawansowanym MitM. |
| Zapasowy pin i plan wymiany | Posiadamy | Wdrożono pin zapasowy certyfikatu pośredniego YR1 (`LoMHBotttI...`) | Gdy użyty jest Pinning, certyfikat kiedyś wygasa, a to wymaga zapasowego hasha na wypadek rotacji serwera. |
| Różnice między debug a release | Są różnice | Wydzielone `debug-overrides` do inspekcji. | Ułatwienie audytu na etapie deweloperskim bez osłabiania paczki docelowej (release). |

## 1.4 Decyzje

1.  **Dostosowanie domyślnej autoryzacji domen za pomocą Certificate Pinning**: Zamiast ręcznej wtyczki do klienta Ktor, używamy certyfikatu głównego i zapasowego (backup pin) wpiętych na natywnym poziomie platformy w pliku `network_security_config.xml` w tagu `<domain-config>`. Automatycznie obejmuje to każde API (Auth, REST, Storage) dla określonej domeny.
    *   *Dowód/Źródło*: Zmiana w `network_security_config.xml`, OWASP MASVS-NETWORK-2.
2.  **Modyfikacja `network_security_config.xml`**: Oddzielenie konfiguracji systemowej chroniącej release od `debug-overrides` pozwalającego na użycie proxy (np. z własnym certyfikatem user CA) podczas programowania, bez obniżania bezpieczeństwa finalnej aplikacji.
    *   *Dowód/Źródło*: `network_security_config.xml`, dokumentacja Android "Network security configuration" oraz wytyczne z prezentacji.