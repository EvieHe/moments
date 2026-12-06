#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=app/src/main/assets
mkdir -p "$dir"
model="$dir/interactive_segmentation.task"
digest=38431bc66b883404e8397f74c3579404315b9b52b04a46c6346fe906a7309b03
verify() { printf '%s  %s\n' "$digest" "$1" | shasum -a 256 -c -; }
if [[ -f "$model" ]] && verify "$model"; then exit 0; fi
tmp="$(mktemp "$dir/model.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
curl --fail --location --retry 3 --max-time 180 https://storage.googleapis.com/mediapipe-models/interactive_segmenter_v2/magic_touch/int8/1/interactive_segmentation.task -o "$tmp"
verify "$tmp"
mv "$tmp" "$model"
