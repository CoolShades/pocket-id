#!/usr/bin/env bash
# Runtime smoke test of a built image: start it on an empty data dir and check that it serves, and that the
# fork's feature is live (public config carries its keys, the settings route exists).
#   smoke.sh <image>
set -euo pipefail
IMAGE=${1:?image}
NAME=pocket-id-smoke-$$
PORT=${SMOKE_PORT:-14119}
cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker run -d --name "$NAME" -p "127.0.0.1:$PORT:1411" \
  -e APP_URL="http://localhost:$PORT" \
  -e ENCRYPTION_KEY="$(head -c 32 /dev/urandom | base64)" \
  "$IMAGE" >/dev/null
ok=""
for _ in $(seq 1 90); do
  if curl -fsS -m 3 "http://127.0.0.1:$PORT/healthz" >/dev/null 2>&1; then ok=1; break; fi
  docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null | grep -q true || break
  sleep 2
done
if [ -z "$ok" ]; then
  echo "smoke: $IMAGE never became healthy"; docker logs --tail 60 "$NAME" 2>&1; exit 1
fi
CFG=$(curl -fsS -m 5 "http://127.0.0.1:$PORT/api/application-configuration")
for k in dynamicBackgroundEnabled dynamicBackgroundTheme dynamicBackgroundParticleSize; do
  grep -q "\"$k\"" <<<"$CFG" || { echo "smoke: public config lacks $k"; echo "$CFG" | head -c 600; exit 1; }
done
code=$(curl -s -o /dev/null -w '%{http_code}' -m 5 "http://127.0.0.1:$PORT/settings/admin/application-configuration/dynamic-background")
case "$code" in 200|302|303|307) ;; *) echo "smoke: settings route returned $code"; exit 1 ;; esac
if docker logs "$NAME" 2>&1 | grep -E '"level":"(ERROR|FATAL)"|level=(ERROR|FATAL)| ERROR ' | head -5 | grep -q .; then
  echo "smoke: errors in the log:"; docker logs "$NAME" 2>&1 | grep -E 'ERROR|FATAL' | head -10; exit 1
fi
echo "smoke: $IMAGE healthy, feature keys present, settings route $code"
