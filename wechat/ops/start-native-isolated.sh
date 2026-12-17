#!/usr/bin/env bash
# Activate a previously verified native runtime, only on the dedicated stage host.
set -euo pipefail
umask 077
[[ "$SSH_HOST" == 106.52.184.94 && "$SSH_USER" == ubuntu && "$NATIVE_SHA" =~ ^[a-f0-9]{40}$ ]]
[[ "${WX_SECRET:-}" =~ ^[a-fA-F0-9]{32}$ ]] || { echo STAGE_WX_SECRET_REQUIRED; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
printf '%s\n' "$SSH_PRIVATE_KEY" | tr -d '\r' > "$work/key"
printf '%s\n' "$SSH_KNOWN_HOSTS" > "$work/known_hosts"
unset SSH_PRIVATE_KEY SSH_KNOWN_HOSTS
ssh-keygen -F "$SSH_HOST" -f "$work/known_hosts" > "$work/matched"
ssh-keygen -lf "$work/matched" | grep -F 'SHA256:cYEtj8IaOfdWqtixBdPkWp9ODj6OG4HNxZlAzLnORSo' >/dev/null
ssh_cmd=(ssh -i "$work/key" -o IdentitiesOnly=yes -o HostKeyAlgorithms=ssh-ed25519 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$work/known_hosts" -o BatchMode=yes -o ConnectTimeout=10 "$SSH_USER@$SSH_HOST")
"${ssh_cmd[@]}" "sudo -n test -f /srv/moments-stage/native-releases/$NATIVE_SHA/server/main.cjs && sudo -n test -x /opt/moments-stage-node/v24.24.0/bin/node"
# Refuse to replace another service, or overwrite identity if already enrolled.
"${ssh_cmd[@]}" 'if ss -H -ltn | awk '\''$4 ~ /:8787$/ {found=1} END {exit !found}'\''; then echo STAGE_PORT_OCCUPIED; exit 1; fi'
printf '%s\n' "$WX_SECRET" | "${ssh_cmd[@]}" 'sudo -n bash -c '\''
set -euo pipefail
umask 077
IFS= read -r wx
[[ "$wx" =~ ^[a-fA-F0-9]{32}$ ]]
dir=/etc/moments-stage
if [[ -e "$dir/stage.env" ]]; then
  grep -Fxq -f <(printf "WX_SECRET=%s\n" "$wx") "$dir/stage.env" && grep -qxF "WX_APPID=wxdbc1520a7b38c640" "$dir/stage.env" && grep -qxF "MOMENTS_ALLOW_TEST_PUBLISH=no" "$dir/stage.env" && grep -qxF "MOMENTS_TEST_OPENIDS=" "$dir/stage.env" || { echo STAGE_CONFIG_ALREADY_PRESENT_DIFFERENT; exit 1; }
  echo STAGE_CONFIG_REUSED; exit 0
fi
key=$(openssl rand -hex 32)
tmp=$(mktemp "$dir/.env.XXXXXX")
trap "rm -f \"$tmp\"" EXIT
printf "MOMENTS_MODE=isolated\nMOMENTS_ALLOW_TEST_PUBLISH=no\nMOMENTS_KEY=%s\nWX_APPID=wxdbc1520a7b38c640\nWX_SECRET=%s\nMOMENTS_TEST_OPENIDS=\n" "$key" "$wx" > "$tmp"
chmod 0600 "$tmp"
mv -T "$tmp" "$dir/stage.env"
'\'''
unset WX_SECRET
"${ssh_cmd[@]}" "sudo -n bash -s -- '$NATIVE_SHA'" <<'REMOTE'
set -euo pipefail
sha="$1"
[[ "$sha" =~ ^[a-f0-9]{40}$ ]]
if ss -H -ltn | awk '$4 ~ /:8787$/ {found=1} END {exit !found}'; then echo STAGE_PORT_OCCUPIED; exit 1; fi
cat > /etc/systemd/system/moments-stage-native.service <<UNIT
[Unit]
Description=Moments private isolated stage API (native fallback)
After=network-online.target
[Service]
User=moments-stage-native
Group=moments-stage-native
EnvironmentFile=/etc/moments-stage/stage.env
Environment=MOMENTS_DATA=/var/lib/moments-stage-native
Environment=MOMENTS_BIND_HOST=127.0.0.1
Environment=PORT=8787
Environment=NODE_OPTIONS=--max-old-space-size=512
WorkingDirectory=/srv/moments-stage/native-releases/$sha
ExecStart=/opt/moments-stage-node/v24.24.0/bin/node server/main.cjs
StateDirectory=moments-stage-native
StateDirectoryMode=0700
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictSUIDSGID=yes
CapabilityBoundingSet=
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
UMask=0077
MemoryMax=1G
CPUQuota=150%
TasksMax=96
Restart=no
UNIT
systemd-analyze verify /etc/systemd/system/moments-stage-native.service
systemctl daemon-reload
systemctl start moments-stage-native.service
for i in $(seq 1 20); do
  if body=$(curl --fail --silent --max-time 2 http://127.0.0.1:8787/health); then
    [[ "$body" == *'"ok":true'* && "$body" == *'"publishing":false'* ]]
    echo STAGE_NATIVE_CLOSED_API_READY
    exit 0
  fi
  sleep 1
done
systemctl stop moments-stage-native.service
exit 1
REMOTE
