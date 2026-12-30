#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp "$root/scripts/performance-playback-phase-check.swift" "$tmp/main.swift"
swiftc -O -swift-version 5 "$root/App/NotebookPlaybackPhaseState.swift" "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
