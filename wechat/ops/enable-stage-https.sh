#!/usr/bin/env bash
# Only publish the health check; authoring endpoints stay inaccessible until opt-in.
set -euo pipefail
umask 077
[[ "$SSH_HOST" == 106.52.184.94 && "$SSH_USER" == ubuntu ]]
domain=stage-moments.eviehe.cn
resolved=$(getent ahostsv4 "$domain" | awk '{print $1}' | sort -u)
[[ "$resolved" == "$SSH_HOST" ]] || { echo STAGE_DNS_MISMATCH; exit 1; }
if command -v dig >/dev/null && [[ -n "$(dig +short AAAA "$domain")" ]]; then
  echo STAGE_AAAA_REQUIRES_VERIFICATION; exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' "$SSH_PRIVATE_KEY" | tr -d '\r' > "$work/key"
printf '%s\n' "$SSH_KNOWN_HOSTS" > "$work/known_hosts"
unset SSH_PRIVATE_KEY SSH_KNOWN_HOSTS
ssh-keygen -F "$SSH_HOST" -f "$work/known_hosts" > "$work/matched"
ssh-keygen -lf "$work/matched" | grep -F 'SHA256:cYEtj8IaOfdWqtixBdPkWp9ODj6OG4HNxZlAzLnORSo' >/dev/null
ssh_cmd=(ssh -i "$work/key" -o IdentitiesOnly=yes -o HostKeyAlgorithms=ssh-ed25519 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$work/known_hosts" -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15 "$SSH_USER@$SSH_HOST")
expected=$(sha256sum wechat/ops/isolated/Caddyfile.health | awk '{print $1}')
"${ssh_cmd[@]}" "bash -s -- '$expected'" <<'REMOTE'
set -euo pipefail
expected="$1"
curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8787/health | grep -F '"publishing":false' >/dev/null
if [[ -e /etc/caddy/Caddyfile ]] || command -v caddy >/dev/null; then
  if sudo -n test -f /etc/caddy/Caddyfile.moments-original && [[ "$(sudo -n sha256sum /etc/caddy/Caddyfile | awk '{print $1}')" == "$expected" ]]; then
    echo STAGE_PROXY_REUSING_VERIFIED_CONFIG; exit 0
  fi
  echo STAGE_PROXY_ALREADY_PRESENT; exit 1
fi
if ss -H -ltn | awk '$4 ~ /:(80|443)$/ {found=1} END {exit !found}'; then echo STAGE_HTTPS_PORT_BUSY; exit 1; fi
sudo -n apt-get -o Acquire::Retries=3 update -qq
sudo -n env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y -qq --no-install-recommends caddy
sudo -n systemctl stop caddy
sudo -n cp -a /etc/caddy/Caddyfile /etc/caddy/Caddyfile.moments-original
REMOTE
"${ssh_cmd[@]}" 'sudo -n tee /etc/caddy/Caddyfile >/dev/null' < wechat/ops/isolated/Caddyfile.health
"${ssh_cmd[@]}" 'sudo -n caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile && sudo -n systemctl enable --now caddy'
# Public CA and hostname verification, no -k. Never log private paths/references.
for _ in $(seq 1 24); do
  if body=$(curl --fail --silent --show-error --connect-timeout 5 --max-time 8 "https://$domain/health" 2>/dev/null); then
    if [[ "$body" == *'"ok":true'* && "$body" == *'"publishing":false'* ]]; then
      code=$(curl --silent --output /dev/null --write-out '%{http_code}' --max-time 10 "https://$domain/v1/session")
      [[ "$code" == 404 ]]
      echo STAGE_HTTPS_PUBLIC_HEALTH_ONLY
      exit 0
    fi
  fi
  sleep 5
done
echo STAGE_HTTPS_NOT_YET_REACHABLE
exit 1
