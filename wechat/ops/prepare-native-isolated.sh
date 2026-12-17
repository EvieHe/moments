#!/usr/bin/env bash
# Alternate private runtime delivery: direct official Node download, Ubuntu FFmpeg.
# No service is started and no app identity or media is involved.
set -euo pipefail
umask 077
[[ "$SSH_HOST" == 106.52.184.94 && "$SSH_USER" == ubuntu && "$GITHUB_SHA" =~ ^[a-f0-9]{40}$ ]]
version=v24.24.0
file="node-$version-linux-x64.tar.xz"
sum=$(curl -fsSL --retry 2 --max-time 30 "https://nodejs.org/dist/$version/SHASUMS256.txt" | awk -v f="$file" '$2==f {print $1}')
[[ "$sum" =~ ^[a-f0-9]{64}$ ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' "$SSH_PRIVATE_KEY" | tr -d '\r' > "$work/key"
printf '%s\n' "$SSH_KNOWN_HOSTS" > "$work/known_hosts"
unset SSH_PRIVATE_KEY SSH_KNOWN_HOSTS
ssh-keygen -F "$SSH_HOST" -f "$work/known_hosts" > "$work/matched"
ssh-keygen -lf "$work/matched" | grep -F 'SHA256:cYEtj8IaOfdWqtixBdPkWp9ODj6OG4HNxZlAzLnORSo' >/dev/null
ssh_cmd=(ssh -i "$work/key" -o IdentitiesOnly=yes -o HostKeyAlgorithms=ssh-ed25519 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$work/known_hosts" -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15 "$SSH_USER@$SSH_HOST")
"${ssh_cmd[@]}" "sudo -n bash -s -- '$version' '$sum'" <<'REMOTE'
set -euo pipefail
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_ID" == 24.04 && "$(uname -m)" == x86_64 ]]
version="$1"; sum="$2"
[[ "$version" == v24.24.0 && "$sum" =~ ^[a-f0-9]{64}$ ]]
if ! command -v ffmpeg >/dev/null || ! command -v ffprobe >/dev/null; then
  sudo -n apt-get -o DPkg::Lock::Timeout=120 install -y -qq --no-install-recommends ffmpeg ca-certificates xz-utils
fi
base=/opt/moments-stage-node
install -d -m 0755 "$base"
if [[ ! -x "$base/$version/bin/node" ]]; then
  tmp=$(mktemp -d "$base/.download.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  file="node-$version-linux-x64.tar.xz"
  curl -fsSL --retry 2 --max-time 240 "https://nodejs.org/dist/$version/$file" -o "$tmp/$file"
  printf '%s  %s\n' "$sum" "$tmp/$file" | sha256sum -c -
  mkdir "$tmp/node"
  tar -xJf "$tmp/$file" -C "$tmp/node" --strip-components=1 --no-same-owner
  mv -T "$tmp/node" "$base/$version"
fi
[[ "$("$base/$version/bin/node" --version)" == "$version" ]]
ffmpeg -version | head -1
ffprobe -version | head -1
getent passwd moments-stage-native >/dev/null || useradd --system --no-create-home --shell /usr/sbin/nologin moments-stage-native
install -d -m 0755 /opt/moments-stage-node/releases
install -d -m 0700 /etc/moments-stage
install -d -o moments-stage-native -g moments-stage-native -m 0700 /var/lib/moments-stage-native
REMOTE
# Tiny server source and synthetic HTTP/FFmpeg regression (no user assets).
tar -C wechat -czf "$work/source.tgz" server tests/server.test.cjs
sum=$(sha256sum "$work/source.tgz" | awk '{print $1}')
"${ssh_cmd[@]}" "sudo -n bash -c 'umask 077; cat > /opt/moments-stage-node/releases/$GITHUB_SHA.tgz'" < "$work/source.tgz"
"${ssh_cmd[@]}" "sudo -n bash -s -- '$GITHUB_SHA' '$sum'" <<'REMOTE'
set -euo pipefail
sha="$1"; sum="$2"
[[ "$sha" =~ ^[a-f0-9]{40}$ && "$sum" =~ ^[a-f0-9]{64}$ ]]
base=/opt/moments-stage-node/releases
printf '%s  %s\n' "$sum" "$base/$sha.tgz" | sha256sum -c -
if [[ ! -d "$base/$sha" ]]; then
  tmp=$(mktemp -d "$base/.extract.XXXXXX")
  tar -xzf "$base/$sha.tgz" -C "$tmp" --no-same-owner --no-same-permissions
  chmod -R a+rX "$tmp"
  chmod 0755 "$tmp"
  mv -T "$tmp" "$base/$sha"
fi
runuser -u moments-stage-native -- test -r "$base/$sha/server/main.cjs"
runuser -u moments-stage-native -- test -x "$base/$sha"
# Separate network namespace contains only loopback; synthetic tests cannot publish externally.
systemd-run --quiet --wait --pipe --collect -p User=moments-stage-native -p Group=moments-stage-native -p PrivateNetwork=yes -p PrivateTmp=yes -p NoNewPrivileges=yes -p ProtectSystem=strict -p MemoryMax=1G -p CPUQuota=150% -p TasksMax=96 --working-directory="$base/$sha" /opt/moments-stage-node/v24.24.0/bin/node --test tests/server.test.cjs
echo STAGE_NATIVE_RUNTIME_VERIFIED
REMOTE
