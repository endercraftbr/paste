#!/usr/bin/env bash
set -Eeuo pipefail
cd /home/container

port=${SERVER_PORT:-8080}
# Chave de envio: variável do egg ou, sem ela, gerada no primeiro início em .upload-key.
key=${PASTE_UPLOAD_KEY:-}
if [[ -z "$key" ]]; then
  [[ -s .upload-key ]] || (umask 077; head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > .upload-key)
  key=$(tr -d '\r\n' < .upload-key)
fi
[[ "$port" =~ ^[0-9]+$ ]] || { echo 'SERVER_PORT inválida.' >&2; exit 1; }
[[ "$key" =~ ^[A-Za-z0-9_-]{24,128}$ ]] || { echo 'Chave de envio inválida (24 a 128 caracteres: letras, números, _ ou -).' >&2; exit 1; }

# bytebin só escuta localmente; quem expõe é o nginx.
export BYTEBIN_HTTP_HOST=127.0.0.1
export BYTEBIN_HTTP_PORT=18080
export BYTEBIN_MISC_KEYLENGTH=${BYTEBIN_MISC_KEYLENGTH:-12}
export BYTEBIN_CONTENT_MAXSIZE=${PASTE_MAX_SIZE_MB:-20}
export BYTEBIN_CONTENT_EXPIRY=$(( ${PASTE_EXPIRY_DAYS:-90} * 1440 ))
export BYTEBIN_RATELIMIT_POST_AMOUNT=300
export BYTEBIN_RATELIMIT_READ_AMOUNT=300

umask 077
mkdir -p /tmp/nginx
cat > /tmp/nginx/nginx.conf <<CONF
daemon off;
worker_processes 1;
pid /tmp/nginx/nginx.pid;
error_log /dev/stderr warn;
events { worker_connections 512; }
http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    access_log off;
    server_tokens off;
    client_body_temp_path /tmp/nginx/body;
    proxy_temp_path /tmp/nginx/proxy;
    fastcgi_temp_path /tmp/nginx/fastcgi;
    uwsgi_temp_path /tmp/nginx/uwsgi;
    scgi_temp_path /tmp/nginx/scgi;
    gzip on;
    gzip_min_length 1000;
    gzip_types text/plain text/css application/javascript;

    map_hash_bucket_size 256;
    map \$http_x_paste_key \$paste_authorized { default 0; "${key}" 1; }
    map \$http_cf_connecting_ip \$client_ip { default \$http_cf_connecting_ip; "" \$remote_addr; }

    server {
        listen ${port};
        root /opt/paste/web;
        add_header X-Robots-Tag "noindex, nofollow" always;
        add_header X-Content-Type-Options nosniff always;
        add_header Referrer-Policy no-referrer always;

        # Envio somente com a chave (bot da Ester). Leitura é pública pelo link.
        location = /data/post {
            if (\$paste_authorized = 0) { return 403; }
            client_max_body_size ${BYTEBIN_CONTENT_MAXSIZE}m;
            proxy_set_header X-Real-IP \$client_ip;
            proxy_set_header X-Forwarded-For \$client_ip;
            proxy_pass http://127.0.0.1:18080/post;
        }
        location = /data/ { return 404; }
        location /data/ {
            limit_except GET OPTIONS { deny all; }
            proxy_set_header X-Real-IP \$client_ip;
            proxy_set_header X-Forwarded-For \$client_ip;
            proxy_pass http://127.0.0.1:18080/;
        }
        location / { try_files \$uri \$uri/index.html /index.html; }
        location /assets/ { try_files \$uri =404; }
    }
}
CONF

java_pid='' nginx_pid=''
shutdown() {
  trap - INT TERM EXIT
  for pid in $nginx_pid $java_pid; do kill -TERM "$pid" 2>/dev/null || true; done
  wait || true
}
trap 'shutdown; exit 0' INT TERM
trap shutdown EXIT

# /tmp do Wings é noexec: a biblioteca nativa do SQLite precisa ser extraída no volume.
mkdir -p /home/container/.tmp
java ${JAVA_OPTS:--XX:MaxRAMPercentage=60.0} -Djava.io.tmpdir=/home/container/.tmp -Dorg.sqlite.tmpdir=/home/container/.tmp -jar /opt/paste/bytebin.jar &
java_pid=$!
for _ in $(seq 1 60); do
  curl -fsS http://127.0.0.1:18080/health >/dev/null 2>&1 && break
  kill -0 "$java_pid" 2>/dev/null || { echo 'bytebin falhou ao iniciar.' >&2; exit 1; }
  sleep 1
done
curl -fsS http://127.0.0.1:18080/health >/dev/null || { echo 'bytebin não ficou pronto.' >&2; exit 1; }

nginx -e /dev/stderr -c /tmp/nginx/nginx.conf &
nginx_pid=$!
sleep 1
kill -0 "$nginx_pid" 2>/dev/null || exit 1
echo "paste pronto na porta ${port}"
set +e
wait -n "$java_pid" "$nginx_pid"
echo 'bytebin ou nginx encerrou; parando o container.' >&2
exit 1
