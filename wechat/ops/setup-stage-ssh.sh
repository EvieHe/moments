#!/usr/bin/env bash
# Run on the owner's trusted computer, not in the cloud Agent runner.
# Reuse an already verified SSH login only to authorize a separate Moments key.
set -euo pipefail
umask 077
repo=EvieHe/moments
host="${1:?usage: setup-stage-ssh.sh HOST SSH_USER BOOTSTRAP_PRIVATE_KEY}"
user="${2:?missing SSH user}"
old="${3:?missing existing SSH private key}"
key="${MOMENTS_STAGE_KEY:-$HOME/.ssh/moments_stage_gha}"
pin="${MOMENTS_KNOWN_HOSTS:-$HOME/.ssh/known_hosts}"
[[ "$host" =~ ^[a-zA-Z0-9.-]+$ && "$user" =~ ^[a-zA-Z0-9_-]+$ ]] || { echo "Invalid host/user"; exit 1; }
command -v gh >/dev/null || { echo "Install GitHub CLI first"; exit 1; }
gh auth status >/dev/null
gh repo view "$repo" --json nameWithOwner >/dev/null
[[ -r "$old" && -r "$pin" ]] || { echo "Existing local private key or verified known_hosts is missing"; exit 1; }
[[ "$key" != "$old" ]] || { echo "Moments must use a separate key"; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ssh-keygen -F "$host" -f "$pin" | sed '/^#/d' > "$work/pinned" || true
[[ -s "$work/pinned" ]] || { echo "No previously verified host key. Verify the server fingerprint before proceeding."; exit 1; }
opts=(-o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$work/pinned" -o ConnectTimeout=10)
ssh -i "$old" "${opts[@]}" "$user@$host" true
mkdir -p "$(dirname "$key")"
if [[ ! -e "$key" && ! -e "$key.pub" ]]; then
  ssh-keygen -q -t ed25519 -N '' -C moments-stage-github-actions -f "$key"
fi
[[ -f "$key" && -f "$key.pub" ]] || { echo "Incomplete Moments key pair"; exit 1; }
# Ensure the public key matches the private key (compare types and key material).
[[ "$(ssh-keygen -y -f "$key" | awk '{print $1,$2}')" == "$(awk '{print $1,$2}' "$key.pub")" ]] || { echo "Key pair mismatch"; exit 1; }
# Append only this new public key; never overwrite existing authorized_keys.
# restrict disables forwarding, agent forwarding, PTY and user rc; remote
# command execution remains possible under this account, so protect the repo secret.
ssh -i "$old" "${opts[@]}" "$user@$host" 'umask 077; mkdir -p "$HOME/.ssh"; touch "$HOME/.ssh/authorized_keys"; IFS= read -r k; entry="restrict $k"; grep -qxF "$entry" "$HOME/.ssh/authorized_keys" || printf "%s\n" "$entry" >> "$HOME/.ssh/authorized_keys"' < "$key.pub"
ssh -i "$key" "${opts[@]}" "$user@$host" true
gh variable set TENCENT_SSH_HOST --repo "$repo" --body "$host"
gh variable set TENCENT_SSH_USER --repo "$repo" --body "$user"
gh secret set TENCENT_SSH_PRIVATE_KEY --repo "$repo" < "$key"
gh secret set TENCENT_SSH_KNOWN_HOSTS --repo "$repo" < "$work/pinned"
echo "Moments SSH authorization configured. Ask the developer to rerun the read-only probe."
