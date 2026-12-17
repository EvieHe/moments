#!/usr/bin/env bash
# Dedicated new server ONLY; no public listeners, no real media/credentials.
set -euo pipefail
umask 077
[[ "$SSH_HOST" == 106.52.184.94 && "$SSH_USER" == ubuntu && "$GITHUB_SHA" =~ ^[a-f0-9]{40}$ ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' "$SSH_PRIVATE_KEY" | tr -d '\r' > "$work/key"
printf '%s\n' "$SSH_KNOWN_HOSTS" > "$work/known_hosts"
unset SSH_PRIVATE_KEY SSH_KNOWN_HOSTS
ssh-keygen -F "$SSH_HOST" -f "$work/known_hosts" > "$work/matched"
ssh-keygen -lf "$work/matched" | grep -F 'SHA256:cYEtj8IaOfdWqtixBdPkWp9ODj6OG4HNxZlAzLnORSo' >/dev/null
ssh_cmd=(ssh -i "$work/key" -o IdentitiesOnly=yes -o HostKeyAlgorithms=ssh-ed25519 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$work/known_hosts" -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15 "$SSH_USER@$SSH_HOST")
"${ssh_cmd[@]}" 'bash -s' <<'REMOTE'
set -euo pipefail
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_ID" == 24.04 ]]
[[ "$(uname -m)" == x86_64 ]]
sudo -n true
if ss -H -ltn | awk '$4 ~ /:8787$/ {found=1} END {exit !found}'; then echo STAGE_PORT_BUSY; exit 1; fi
if command -v docker >/dev/null && [[ -n "$(sudo -n docker ps -aq)" ]]; then echo STAGE_EXISTING_CONTAINERS; exit 1; fi
sudo -n apt-get -o Acquire::Retries=3 update -qq
sudo -n env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y -qq --no-install-recommends docker.io docker-compose-v2 ca-certificates
sudo -n systemctl enable --now docker
sudo -n docker version --format '{{.Server.Version}}'
sudo -n docker compose version
sudo -n install -d -m 0700 /etc/moments-stage
sudo -n install -d -m 0750 /srv/moments-stage
printf 'STAGE_RUNTIME_READY\n'
REMOTE
# Build on Actions rather than requiring Docker Hub connectivity in Guangzhou.
# Direct transfer from trusted job over pinned SSH; no public registry or media.
docker save "moments-stage-api:$GITHUB_SHA" | gzip -1 | "${ssh_cmd[@]}" 'sudo -n docker load'
"${ssh_cmd[@]}" "bash -s -- '$GITHUB_SHA'" <<'REMOTE'
set -euo pipefail
sha="$1"
[[ "$sha" =~ ^[a-f0-9]{40}$ ]]
image="moments-stage-api:$sha"
# Ephemeral credential-free smoke test of runtime, with no network or published ports.
# Dummy nonempty values satisfy config parser only; NO identity verification is claimed.
sudo -n docker run --rm --network none --read-only --tmpfs /tmp:size=64m,mode=1777 --tmpfs /data:size=16m,uid=1000,gid=1000,mode=0700 --cap-drop ALL --security-opt no-new-privileges --memory 1g --cpus 1.5 --pids-limit 96 -e MOMENTS_MODE=isolated -e MOMENTS_DATA=/data -e WX_APPID=isolated-smoke-not-real -e WX_SECRET=isolated-smoke-not-real --entrypoint sh "$image" -ec '
  node --version; ffmpeg -version | head -1; ffprobe -version | head -1
  export MOMENTS_KEY=$(node -p "require(\"node:crypto\").randomBytes(32).toString(\"hex\")")
  node server/main.cjs & pid=$!; trap "kill $pid 2>/dev/null || true" EXIT
  node -e "(async()=>{for(let i=0;i<30;i++){try{let r=await fetch(\"http://127.0.0.1:8787/health\"),j=await r.json();if(r.ok&&j.ok===true&&j.publishing===false){console.log(\"STAGE_PRIVATE_HEALTH_OK\");return}}catch{}await new Promise(r=>setTimeout(r,300))}process.exit(1)})()"
'
echo STAGE_BOOTSTRAP_COMPLETE
REMOTE
