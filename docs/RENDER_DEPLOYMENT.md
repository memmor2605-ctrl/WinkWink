# Wdrożenie WinkWink na Render (instrukcja „z telefonu”)

> **Uczciwie:** kod i ta instrukcja zostały przygotowane bez budowania, uruchamiania i wdrażania (brak Gradle, Dockera i sieci). Pierwszy deploy może wymagać drobnych poprawek — dlatego w pkt 13 jest opis, jak czytać logi.

## 0. Jak to działa w tym repozytorium
- Repozytorium GitHub zawiera w katalogu głównym: `Dockerfile`, `.github/workflows/build.yml` oraz **projekt jako plik `.zip`** (np. `winkwink-stage13i.zip`).
- `Dockerfile` sam wypakowuje `.zip`, buduje backend (`gradle buildFatJar`) i uruchamia serwer. Nie musisz niczego rozpakowywać.
- Gdy wgrasz nowy `.zip` (nowy etap), Render po `Manual Deploy` zbuduje nową wersję. **Trzymaj w katalogu głównym jeden plik `.zip`** (kolejny wybierany jest wg daty; w razie wątpliwości ustaw zmienną `WINKWINK_SOURCE_ZIP=nazwa-pliku.zip`).
- Opcjonalnie: `render.yaml` w katalogu głównym to gotowy Blueprint (Render → *New* → *Blueprint*), który zakłada bazę i serwis jednym krokiem. Poniżej opisana jest ścieżka ręczna.

## 1. Połącz GitHub z Render
1. Wejdź na https://render.com → **Get Started** → **GitHub** (logowanie kontem GitHub).
2. Gdy Render zapyta o dostęp: **Only select repositories** → wybierz repozytorium WinkWink → **Install**.

## 2. Utwórz PostgreSQL
1. **New +** → **PostgreSQL**.
2. **Name:** `winkwink-db` · **Database:** `winkwink` · **User:** `winkwink`.
3. **Region:** wybierz jeden (np. Frankfurt) i **zapamiętaj go** — serwis z pkt 3 musi być w tym samym regionie.
4. **Instance Type:** Free (do testów) → **Create Database**.
5. Poczekaj na status *Available*. Na stronie bazy, w sekcji **Connections**, skopiuj **Internal Database URL** (zaczyna się od `postgresql://…`). To będzie `DATABASE_URL`. Traktuj go jak hasło — nie wklejaj nigdzie poza Render.

> Bezpłatne bazy Render mają ograniczony czas życia i mało miejsca/połączeń — aktualne warunki sprawdź na stronie bazy w Render. Dane na bezpłatnej bazie nie nadają się do prawdziwych użytkowników.

## 3. Utwórz Web Service
**New +** → **Web Service** → wybierz repozytorium WinkWink → **Connect**.

| Pole | Wartość |
|---|---|
| Name | `winkwink-backend` (z tego powstanie adres `https://winkwink-backend.onrender.com`; jeśli nazwa zajęta, Render dopisze końcówkę) |
| Language / Runtime | **Docker** |
| Branch | `main` |
| Region | ten sam co baza |
| **Root Directory** | **zostaw puste** |
| **Dockerfile Path** | `./Dockerfile` |
| Instance Type | Free (do testów) |

W **Advanced**:
- **Health Check Path:** `/healthz`
- **Auto-Deploy:** wg uznania (przy *On Commit* każdy push do `main` uruchamia nowy build).

Nie klikaj jeszcze **Create** — najpierw zmienne (pkt 4) w sekcji **Environment Variables** na tym samym formularzu.

## 4. Zmienne środowiskowe (Environment Variables)
Wymagane:

| Nazwa | Wartość |
|---|---|
| `WINKWINK_ENV` | `production` |
| `WINKWINK_TRUST_PROXY` | `true` (Render kończy HTTPS przed serwerem; serwer i tak sam wykrywa Render po `RENDER=true`) |
| `DATABASE_URL` | **Internal Database URL** z pkt 2 |
| `WINKWINK_JWT_SECRET` | losowy ciąg **min. 32 znaki** (najlepiej 48+). Wygeneruj w menedżerze haseł. Nie zmieniaj później bez potrzeby — zmiana wylogowuje wszystkich |

Port (`PORT`) ustawia Render automatycznie — **nie dodawaj go**. Nie dodawaj też `WINKWINK_PORT`.

Opcjonalne:

| Nazwa | Domyślnie | Uwagi |
|---|---|---|
| `WINKWINK_DB_POOL_SIZE` | `5` | maks. połączeń z bazą |
| `WINKWINK_DB_SSLMODE` | `require` | tylko gdy trzeba zmienić (patrz pkt 13) |
| `WINKWINK_DB_MIGRATE_ON_START` | `true` | migracje Flyway przy starcie |
| `WINKWINK_RATE_LIMIT_PER_MINUTE` | `120` | limit żądań na IP |
| `WINKWINK_LOG_LEVEL` | `INFO` | |
| `WINKWINK_S3_BUCKET`, `WINKWINK_S3_ENDPOINT`, `WINKWINK_S3_REGION`, `WINKWINK_S3_ACCESS_KEY_ID`, `WINKWINK_S3_SECRET_ACCESS_KEY`, `WINKWINK_S3_PATH_STYLE` | brak | trwałe media — pkt 4a |
| `WINKWINK_FCM_CREDENTIALS_FILE` | brak (push wyłączony) | patrz `docs/FIREBASE.md`; klucz Firebase dodaj w Render jako **Secret File** (Environment → Secret Files), a w zmiennej podaj ścieżkę `/etc/secrets/<nazwa-pliku>` |
| `WINKWINK_SOURCE_ZIP` | najnowszy `.zip` | tylko gdy w repo jest kilka archiwów |

Wszystkie sekrety (hasło bazy, JWT, klucze S3, klucz Firebase) trzymaj **wyłącznie** w Render Environment. Serwer odmówi startu (i napisze dlaczego w logach), gdy brakuje wymaganej zmiennej, JWT jest krótszy niż 32 znaki albo baza nie ma SSL w trybie `production`.

Teraz **Create Web Service**. Pierwszy build trwa kilka minut.

### 4a. Media (zdjęcia, głosówki, dokumenty, avatary)
Render **nie ma bezpłatnego trwałego dysku**: pliki zapisane na dysku kontenera znikają przy każdym restarcie/deployu (metadane w PostgreSQL zostają, ale pliki nie). Do prawdziwego użycia potrzebny jest magazyn zgodny z S3 — kod jest gotowy, wystarczy ustawić zmienne:

1. Załóż konto w usłudze z magazynem S3 (np. Cloudflare R2, Backblaze B2, Supabase Storage — **sprawdź aktualne darmowe limity i wymagania**; płatny storage nie jest wymagany do dalszych testów).
2. Utwórz **prywatny** bucket i klucz dostępu z uprawnieniami: odczyt, zapis, usuwanie, listowanie.
3. W Render dodaj: `WINKWINK_S3_BUCKET` (nazwa bucketu), `WINKWINK_S3_ENDPOINT` (adres **https://…** S3 z panelu usługi), `WINKWINK_S3_REGION` (Cloudflare R2: `auto`; Backblaze: region z adresu, np. `us-west-004`), `WINKWINK_S3_ACCESS_KEY_ID`, `WINKWINK_S3_SECRET_ACCESS_KEY`. `WINKWINK_S3_PATH_STYLE` zostaw domyślne (`true`).
4. W logach po starcie zobaczysz `Media storage: S3-compatible bucket …`. Bez tego zobaczysz ostrzeżenie `Media are stored on the local filesystem…` — serwer działa, ale media będą znikać.

Pliki nigdy nie są publiczne: aplikacja pobiera je przez backend z tokenem, a bucket ma pozostać prywatny.

## 5. Adres backendu
Na górze strony serwisu w Render widać adres w rodzaju `https://winkwink-backend.onrender.com`. To jest adres, który wpiszesz w Androidzie (pkt 8). Bez `/` i bez `/api/v1` na końcu.

## 6. Sprawdź, czy serwer działa
W przeglądarce telefonu otwórz:
1. `https://TWOJ-ADRES.onrender.com/healthz` → ma pokazać `{"status":"ok"}` (serwer żyje).
2. `https://TWOJ-ADRES.onrender.com/api/v1/health` → ma pokazać `"status":"ok"` i `"database":{"status":"up",…}`. `"degraded"` / HTTP 503 = serwer żyje, ale nie łączy się z bazą (pkt 13).

W logach (Render → serwis → **Logs**) szukaj: `Database migrations executed: 17` (przy pierwszym starcie na pustej bazie; kolejne starty: `0`) oraz `Responding at` / `Application started`.

**Uwaga (plan Free):** serwis „zasypia” po ok. 15 min bez ruchu; pierwsze żądanie po przerwie może trwać ~30–60 s. Aplikacja ma dłuższe limity czasu, ale pierwsze logowanie po przerwie może być wolne.

## 7. Co jest w kodzie (dla orientacji)
- `GET /healthz` — liveness dla Render (bez bazy, bez szczegółów, dostępny też bez nagłówka HTTPS, bo kontrola zdrowia Render idzie wewnętrznie).
- `GET /api/v1/health` — pełny stan (z bazą); wymaga HTTPS (przez proxy Render jest spełnione).
- WebSocket: `wss://TWOJ-ADRES.onrender.com/api/v1/ws` (aplikacja sama używa WSS, bo adres jest `https://`).

## 8. Połącz Androida z backendem
Adres ustawiasz w **jednym** miejscu. Najłatwiej z telefonu — zmienna w GitHub:
1. GitHub → repozytorium → **Settings** → **Secrets and variables** → **Actions** → zakładka **Variables** → **New repository variable**.
2. **Name:** `WINKWINK_API_BASE_URL` · **Value:** `https://TWOJ-ADRES.onrender.com` → **Add variable**.
3. **Actions** → workflow **Build WinkWink APK** → **Run workflow**.
4. Po zakończeniu pobierz artefakt `winkwink-debug-apk` (to ZIP z `.apk`), rozpakuj i zainstaluj.
5. Jeśli instalacja zgłasza konflikt/„aplikacja nie została zainstalowana” (każdy build CI jest podpisany innym kluczem debug), **odinstaluj starą wersję** i zainstaluj ponownie.

Alternatywy (ten sam adres, tylko inne miejsce): wpis `apiBaseUrl=…` w `android/winkwink-server.properties` (w projekcie) albo `-Pwinkwink.apiBaseUrl=…` przy lokalnym buildzie. Kolejność: `-P` → zmienna `WINKWINK_API_BASE_URL` → plik. Osobny adres tylko dla debug: `WINKWINK_API_BASE_URL_DEBUG` / `apiBaseUrlDebug`.

Build przerwie się z czytelnym komunikatem, gdy adres nie zaczyna się od `https://` albo kończy na `/api/v1`. Build **release** przerwie się też, gdy adresu nie ustawiono. Zainstalowana aplikacja zbudowana **bez** adresu pokaże komunikat „Adres serwera nie jest skonfigurowany w tej wersji aplikacji…” zamiast ogólnego błędu sieci.

## 9. Pierwsze testy
1. Otwórz aplikację → **Rejestracja**: e-mail, hasło (zgodne z wymaganiami ekranu), nick → utworzy się konto i profil (`ww_…`).
2. Wyloguj się i **zaloguj** tym samym kontem.
3. Dodaj post, wyszukaj użytkownika, wyślij wiadomość (do drugiego konta na drugim telefonie/emulatorze) — to sprawdza REST i WebSocket.
4. Zdjęcia/avatar: działają, ale **trwale** tylko po skonfigurowaniu S3 (pkt 4a).
5. W Render → **Logs** zobacz, że żądania `/api/v1/auth/register` i `/api/v1/auth/login` kończą się kodami 2xx (logi nie zawierają haseł ani tokenów).

Znane ograniczenie: reset hasła nie działa (brak dostawcy poczty) — w becie zapomniane hasło wymaga ręcznej interwencji w bazie.

## 10. Aktualizacja backendu
Wgraj nowy `.zip` projektu do repozytorium (usuń stary — ma zostać jeden). Przy Auto-Deploy build ruszy sam; inaczej: Render → serwis → **Manual Deploy** → **Deploy latest commit**. Migracje Flyway uruchamiają się przy starcie i dopisują tylko nowe (nigdy nie kasują danych; `clean` jest wyłączone).

## 11. Bezpieczeństwo — co warto wiedzieć
- Serwer odrzuca żądania spoza HTTPS (poza `/healthz`), ufa nagłówkom proxy (`X-Forwarded-*`) tylko w trybie `WINKWINK_TRUST_PROXY=true`, a serwis na Render jest osiągalny publicznie wyłącznie przez proxy Render.
- Brak CORS jest zamierzony: API obsługuje aplikację natywną, nie strony w przeglądarce (nie ma żadnych wildcardów).
- Endpointów administracyjnych nie ma; błędy 500 zwracają ogólny komunikat z `requestId` — szczegóły tylko w logach.

## 12. Najczęstsze problemy
| Objaw w logach / aplikacji | Przyczyna i rozwiązanie |
|---|---|
| Build: `no project .zip found in the repository root` | W katalogu głównym repo nie ma pliku `.zip` projektu — wgraj go. |
| Build: `backend/settings.gradle.kts not found inside the archive` | Zły `.zip` (musi zawierać `…/backend/`). Ustaw `WINKWINK_SOURCE_ZIP`. |
| `INVALID CONFIGURATION … Missing required environment variable …` | Brakuje zmiennej z pkt 4 (np. `DATABASE_URL`, `WINKWINK_JWT_SECRET`). |
| `INVALID CONFIGURATION … In production the database URL must set sslmode` | Użyłeś `WINKWINK_DB_URL` bez `sslmode`; użyj `DATABASE_URL` albo dopisz `?sslmode=require`. |
| `DATABASE UNAVAILABLE … ` | Zły `DATABASE_URL`, baza w innym regionie niż serwis (użyj *Internal* URL tylko w tym samym regionie; w innym regionie użyj *External Database URL*) lub baza jeszcze nie jest *Available*. Jeśli komunikat dotyczy SSL, ustaw `WINKWINK_DB_SSLMODE` na `prefer`/`require` zgodnie z wymaganiami bazy. |
| `DATABASE MIGRATION FAILED` | Pełny błąd jest w logu tuż nad tą linią. Nie kasuj bazy — zgłoś treść błędu. |
| Deploy „no open ports detected” / health check nie przechodzi | Sprawdź, czy **Health Check Path** to dokładnie `/healthz`, a serwer nie zakończył się błędem konfiguracji (pierwsze linie logów). |
| `https_required` (403) | Żądanie nie przyszło przez HTTPS/proxy; używaj adresu `https://…onrender.com`. |
| Aplikacja: „Brak połączenia z serwerem…” / timeouty | Serwis na planie Free właśnie się budzi (poczekaj ~1 min i spróbuj ponownie) lub adres w APK jest błędny (pkt 8). |
| Zdjęcia znikają po restarcie | Brak S3 (pkt 4a). |
