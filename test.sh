#!/bin/bash
# test.sh <image>: starts the image the way the README says, logs in, and checks that a restart keeps the settings.
set -euo pipefail
# shellcheck source=upstream.env
image=$1 want=$(. ./upstream.env; echo "$PDM_VERSION $UI_VERSION")
name=pdm-test-$$ port=${PORT:-28443} dir=$(mktemp -d)
cleanup() { docker rm -f "$name" >/dev/null 2>&1 || true; docker volume rm "$name-etc" "$name-lib" >/dev/null 2>&1 || true; rm -rf "$dir"; }
trap cleanup EXIT
fail() { echo "FAIL: $*" >&2; docker logs --tail 40 "$name" >&2; exit 1; }

openssl rand -hex 16 > "$dir/pw"; chmod 644 "$dir/pw"
# A short host name, as in the README: PDM names its certificate after it, and a runner's long
# domain can pass the 64-character limit.
docker run -d --name "$name" --hostname pdm-test --tmpfs /run -p "127.0.0.1:$port:8443" \
  -v "$name-etc:/etc/proxmox-datacenter-manager" -v "$name-lib:/var/lib/proxmox-datacenter-manager" \
  -v "$dir/pw:/run/secrets/pw:ro" -e PDM_ROOT_PASSWORD_FILE=/run/secrets/pw "$image" >/dev/null
url=https://localhost:$port

check() {
  for _ in {1..60}; do curl -fsk -o /dev/null "$url/" && break; sleep 1; done
  curl -fsk "$url/" | grep -q 'Proxmox Datacenter Manager' || fail "no web page"
  curl -fsk -o /dev/null "$url/js/pdm-ui_bundle.js" || fail "no UI script"
  curl -fsk "$url/js/pdm-ui_bg.wasm.gz" -o "$dir/ui.gz" || curl -fsk "$url/js/pdm-ui_bg.wasm" -o "$dir/ui.gz" || fail "no UI program"
  [[ $(wc -c < "$dir/ui.gz") -gt 1000000 ]] || fail "the UI program is too small"
  curl -fsk -c "$dir/c" -o /dev/null "$url/api2/json/access/ticket" --data-urlencode username=root@pam --data-urlencode "password@$dir/pw.raw" || fail "login"
  got=$(curl -fsk -b "$dir/c" "$url/api2/json/version" | jq -r '.data | "\(.version).\(.release) \(."ui-version")"')
  [[ $got == "$want" ]] || fail "version is $got, not $want"
}
tr -d '\n' < "$dir/pw" > "$dir/pw.raw"
check
key=$(docker exec "$name" sha256sum /etc/proxmox-datacenter-manager/auth/authkey.pub)
docker logs "$name" 2>&1 | grep -q 'not on tmpfs' && fail "/run is not on tmpfs"
docker stop -t 15 "$name" >/dev/null
[[ $(docker inspect -f '{{.State.ExitCode}}' "$name") == 0 ]] || fail "did not stop cleanly"
docker start "$name" >/dev/null
check
[[ $key == "$(docker exec "$name" sha256sum /etc/proxmox-datacenter-manager/auth/authkey.pub)" ]] || fail "the restart made new keys"

# If one service dies, the container has to end, so that Docker restarts it.
docker exec "$name" pkill -f libexec/proxmox/proxmox-datacenter-privileged-api
for _ in {1..20}; do [[ $(docker inspect -f '{{.State.Running}}' "$name") == false ]] && break; sleep 1; done
[[ $(docker inspect -f '{{.State.ExitCode}} {{.State.Running}}' "$name") == "1 false" ]] || fail "kept running without one of its services"
echo "OK: $image runs PDM and UI $want"
