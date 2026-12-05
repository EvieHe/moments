#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp "$ROOT/scripts/fast-gesture-check.swift" "$TMP/main.swift"
swiftc "$ROOT/App/NotebookTargetGeometry.swift" "$ROOT/App/StickerSourceFraming.swift" "$ROOT/App/JournalBatchLayout.swift" "$TMP/main.swift" -o "$TMP/check"
"$TMP/check"
