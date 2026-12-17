#!/usr/bin/env bash
# Fixed TAT command. Expects root-owned verified downloads under incoming/ and preinstalled runtime dependencies.
set -euo pipefail
sha="${1:?commit}"
[[ "$sha" =~ ^[a-f0-9]{40}$ ]]
base=/srv/moments-stage
cd "$base"
exec 9>"$base/deploy.lock"
flock -n 9
[[ -f /etc/moments/stage.env ]] && grep -qx MOMENTS_MODE=staging /etc/moments/stage.env || exit 3
[[ -d node_modules/pg && -d node_modules/cos-nodejs-sdk-v5 ]]
command -v ffmpeg >/dev/null
command -v ffprobe >/dev/null
openssl dgst -sha256 -verify /etc/moments/release.pub -signature "incoming/$sha.sig" "incoming/$sha.tgz"
if [[ ! -d "releases/$sha" ]]; then
  mkdir -p releases
  stage=$(mktemp -d "$base/releases/.tmp.XXXXXX")
  tar --no-same-owner --no-same-permissions -xzf "incoming/$sha.tgz" -C "$stage"
  node --check "$stage/server/main.cjs"
  chmod -R a+rX "$stage"
  mv "$stage" "releases/$sha"
fi
prev=$(readlink current || true)
switch_to(){
  ln -sfn "$1" next
  mv -Tf next current
  systemctl restart moments-stage.service
}
if switch_to "releases/$sha"; then
 for i in {1..12}; do
   if curl --max-time 2 -fsS http://127.0.0.1:8787/health | grep -q '"ok":true'; then exit 0; fi
   sleep 1
 done
fi
if [[ "$prev" =~ ^releases/[a-f0-9]{40}$ ]]; then switch_to "$prev"; else systemctl stop moments-stage.service; fi
exit 4
