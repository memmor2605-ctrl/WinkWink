# WinkWink backend — obraz dla Render (Web Service → Docker).
#
# Repozytorium trzyma projekt jako archiwum .zip w katalogu głównym (tak samo korzysta z niego .github/workflows/build.yml).
# Ten Dockerfile sam wypakowuje archiwum i buduje backend. Jeśli kiedyś rozpakujesz projekt do repozytorium
# (katalog winkwink/backend/…), zostanie użyty bezpośrednio — nic nie trzeba zmieniać.
#
# Render: Root Directory = (puste), Dockerfile Path = ./Dockerfile
# Opcjonalnie (gdy w repozytorium jest kilka plików .zip): zmienna środowiskowa WINKWINK_SOURCE_ZIP=nazwa-pliku.zip

FROM gradle:8.10.2-jdk17 AS build
ARG WINKWINK_SOURCE_ZIP=
WORKDIR /ctx
COPY . /ctx
RUN set -eu; \
    DIRECT=$(find /ctx -maxdepth 3 -type f -path '*/backend/settings.gradle.kts' | head -n 1 || true); \
    if [ -n "$DIRECT" ]; then \
      SRC=$(dirname "$DIRECT"); \
      echo ">> Using backend sources from the repository: $SRC"; \
    else \
      if [ -n "$WINKWINK_SOURCE_ZIP" ]; then ZIP="/ctx/$WINKWINK_SOURCE_ZIP"; \
      else ZIP=$(ls -t /ctx/*.zip 2>/dev/null | head -n 1 || true); fi; \
      if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then echo "ERROR: no project .zip found in the repository root"; exit 1; fi; \
      echo ">> Archives in repository root:"; ls -l /ctx/*.zip; \
      echo ">> Using project archive: $ZIP"; \
      mkdir -p /work; cd /work; jar xf "$ZIP"; \
      FOUND=$(find /work -type f -path '*/backend/settings.gradle.kts' | head -n 1 || true); \
      if [ -z "$FOUND" ]; then echo "ERROR: backend/settings.gradle.kts not found inside the archive"; exit 1; fi; \
      SRC=$(dirname "$FOUND"); \
    fi; \
    mkdir -p /src; cp -a "$SRC"/. /src/
WORKDIR /src
RUN gradle --no-daemon buildFatJar

FROM eclipse-temurin:17-jre
RUN useradd --system --uid 10001 winkwink \
 && mkdir -p /var/lib/winkwink/media \
 && chown -R winkwink:winkwink /var/lib/winkwink \
 && chmod 750 /var/lib/winkwink/media
WORKDIR /app
# Domyślny katalog aplikacji (./data/media względem /app) nie jest zapisywalny dla użytkownika non-root — wskazujemy katalog należący do winkwink.
ENV WINKWINK_MEDIA_DIR=/var/lib/winkwink/media
COPY --from=build /src/build/libs/winkwink-server.jar app.jar
USER winkwink
# Bezpłatna instancja Render ma 512 MB RAM: ograniczamy stertę i używamy lekkiego GC. Port podaje Render przez zmienną PORT.
ENV JAVA_OPTS="-XX:MaxRAMPercentage=65 -XX:+UseSerialGC -Xss512k -XX:+ExitOnOutOfMemoryError"
ENTRYPOINT ["sh", "-c", "exec java $JAVA_OPTS -jar app.jar"]
