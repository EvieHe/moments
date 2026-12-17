#!/usr/bin/env bash
# Run only as a reviewed GitHub Actions job. Keep publishing disabled, no public reverse proxy.
set -euo pipefail
umask 077
[[ "$SSH_HOST" == 106.52.184.94 && "$SSH_USER" == ubuntu ]]
[[ "$STAGE_IMAGE_SHA" =~ ^[a-f0-9]{40}$ ]]
[[ "${WX_SECRET:-}" =~ ^[a-fA-F0-9]{32}$ ]] || { echo STAGE_WX_SECRET_REQUIRED; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' "$SSH_PRIVATE_KEY" | tr -d '\r' > "$work/key"
printf '%s\n' "$SSH_KNOWN_HOSTS" > "$work/known_hosts"
unset SSH_PRIVATE_KEY SSH_KNOWN_HOSTS
ssh-keygen -F "$SSH_HOST" -f "$work/known_hosts" > "$work/matched"
ssh-keygen -lf "$work/matched" | grep -F 'SHA256:cYEtj8IaOfdWqtixBdPkWp9ODj6OG4HNxZlAzLnORSo' >/dev/null
ssh_cmd=(ssh -i "$work/key" -o IdentitiesOnly=yes -o HostKeyAlgorithms=ssh-ed25519 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$work/known_hosts" -o BatchMode=yes -o ConnectTimeout=10 "$SSH_USER@$SSH_HOST")
# Before writing anything: only the smoke-tested local image is allowed.
"${ssh_cmd[@]}" "sudo -n docker image inspect 'moments-stage-api:$STAGE_IMAGE_SHA' --format '{{.Id}}' >/dev/null && sudo -n test -d /etc/moments-stage && sudo -n test -d /srv/moments-stage"
# Use a fixed, root-only remote path and keep the signing key stable on repeat runs.
# Credentials are transmitted on stdin, never as shell arguments.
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
"${ssh_cmd[@]}" 'sudo -n tee /srv/moments-stage/runtime.compose.yml >/dev/null' < wechat/ops/isolated/runtime.compose.yml
"${ssh_cmd[@]}" "sudo -n env MOMENTS_STAGE_IMAGE=moments-stage-api:$STAGE_IMAGE_SHA docker compose -f /srv/moments-stage/runtime.compose.yml config --quiet && sudo -n env MOMENTS_STAGE_IMAGE=moments-stage-api:$STAGE_IMAGE_SHA docker compose -f /srv/moments-stage/runtime.compose.yml up -d --no-build --wait --wait-timeout 90 api"
"${ssh_cmd[@]}" 'curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8787/health; echo; echo STAGE_CLOSED_API_READY'
