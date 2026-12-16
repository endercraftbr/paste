#!/usr/bin/env bash
# Sobe a imagem como o Wings faz (usuário qualquer, raiz somente leitura) e testa as regras.
set -Eeuo pipefail
image=$1
key=$(printf "a1%.0s" $(seq 1 32))  # 64 caracteres, como a chave gerada
data=$(mktemp -d); chmod 777 "$data"
docker run -d --name paste-test --read-only --tmpfs /tmp --user 988:988 \
  -e SERVER_PORT=8080 -e PASTE_UPLOAD_KEY=$key -v "$data:/home/container" -p 127.0.0.1:8080:8080 "$image"
trap 'docker logs paste-test; docker rm -f paste-test >/dev/null' EXIT
for _ in $(seq 1 60); do docker logs paste-test 2>&1 | grep -q 'paste pronto' && break; sleep 1; done
u=http://127.0.0.1:8080
expect() { local want=$1; shift; local got; got=$(curl -s -o /dev/null -w '%{http_code}' "$@"); echo "$got (esperado $want): ${*: -1}"; [[ $got == "$want" ]]; }
expect 200 "$u/"
expect 200 "$u/abc123"
expect 403 --data-binary teste "$u/data/post"
expect 403 -H 'X-Paste-Key: errada' --data-binary teste "$u/data/post"
expect 403 -X PUT --data-binary teste "$u/data/abc123"
# 30.000 linhas, comprimidas como o bot envia
seq 1 30000 | sed 's/^/linha /' > /tmp/in.log; gzip -c /tmp/in.log > /tmp/in.gz
loc=$(curl -sf -D - -o /dev/null -H "X-Paste-Key: $key" -H 'Content-Type: text/log' -H 'Content-Encoding: gzip' --data-binary @/tmp/in.gz "$u/data/post" | tr -d '\r' | awk 'tolower($1)=="location:"{print $2}')
echo "chave: $loc"
curl -sf --compressed "$u/data/$loc" | cmp - /tmp/in.log
echo OK
