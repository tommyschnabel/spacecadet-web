# Build Space Cadet Pinball (k4zmu2a decompilation) for the browser with Emscripten,
# then serve it as static files. Game data (PINBALL.DAT etc.) is NOT included:
# mount it at /data.

# Output is wasm, so the build stage always runs natively; only the nginx
# stage is per-platform.
FROM --platform=$BUILDPLATFORM emscripten/emsdk:3.1.74 AS build

ARG SCP_REPO=https://github.com/k4zmu2a/SpaceCadetPinball.git
ARG SCP_COMMIT=cb9b7b886244a27773f66b0b19fdc2998392565e

WORKDIR /src
RUN git init -q . \
 && git remote add origin "$SCP_REPO" \
 && git fetch -q --depth 1 origin "$SCP_COMMIT" \
 && git checkout -q FETCH_HEAD

COPY patches/ /patches/
RUN for p in /patches/*.patch; do patch -p1 < "$p"; done

# Pre-build SDL ports in their own layer so source edits don't refetch them.
RUN embuilder build sdl2 sdl2_mixer

RUN emcmake cmake -S . -B build -DCMAKE_BUILD_TYPE=Release \
 && cmake --build build -j"$(nproc)"

FROM nginx:1.27.3-alpine
RUN apk add --no-cache fluidsynth soundfont-timgm vorbis-tools
COPY render-music.sh /docker-entrypoint.d/40-render-music.sh
COPY scores-dir.sh /docker-entrypoint.d/30-scores-dir.sh
COPY scores.js /etc/nginx/njs/scores.js
# Run nginx unprivileged (as in nginxinc/nginx-unprivileged): no `user` directive,
# pid and temp files under /tmp, and the dirs it writes owned by nginx.
RUN sed -i -e '1i load_module modules/ngx_http_js_module.so;' \
        -e '/^user /d' \
        -e 's,^pid .*,pid /tmp/nginx.pid;,' \
        -e '/^http {/a \    client_body_temp_path /tmp/client_temp;\n    proxy_temp_path /tmp/proxy_temp;\n    fastcgi_temp_path /tmp/fastcgi_temp;\n    uwsgi_temp_path /tmp/uwsgi_temp;\n    scgi_temp_path /tmp/scgi_temp;' \
        /etc/nginx/nginx.conf
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY web/ /usr/share/nginx/html/
COPY --from=build /src/bin/SpaceCadetPinball.js /src/bin/SpaceCadetPinball.wasm /usr/share/nginx/html/
RUN mkdir -p /data /scores /usr/share/nginx/html/music \
 && chown -R nginx:nginx /scores /usr/share/nginx/html/music /var/cache/nginx
USER nginx
VOLUME /scores
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1/healthz || exit 1
