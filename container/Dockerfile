# Imagem única para Pterodactyl: tela (paste) + armazenamento (bytebin) + nginx.
FROM node:lts AS web
WORKDIR /app
COPY package.json yarn.lock ./
RUN corepack disable 2>/dev/null || true; command -v yarn || npm install --global yarn@1; yarn install --frozen-lockfile
COPY . ./
RUN VITE_BYTEBIN_URL=/data/ yarn build

FROM ghcr.io/lucko/bytebin@sha256:11ef6a5ad0e9e0c5fa5281c71ee7a9b75f52665868bd7dc7c6db8c1969b8f96a AS bytebin

# Ubuntu (glibc): o SQLite do bytebin não tem biblioteca nativa para Alpine.
FROM eclipse-temurin:25-jre
RUN apt-get update \
    && apt-get install -y --no-install-recommends nginx-light curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --home-dir /home/container container
COPY --from=bytebin /opt/bytebin/bytebin.jar /opt/paste/bytebin.jar
COPY --from=web /app/dist /opt/paste/web
COPY --chmod=755 container/entrypoint.sh /opt/paste/entrypoint.sh
USER container
ENV HOME=/home/container USER=container
WORKDIR /home/container
CMD ["/opt/paste/entrypoint.sh"]
