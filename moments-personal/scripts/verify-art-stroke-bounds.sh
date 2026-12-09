#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp "$ROOT/scripts/art-stroke-bounds-check.swift" "$TMP/main.swift"
swiftc -O -swift-version 5 "$ROOT/App/StickerArtStrokeBounds.swift" "$TMP/main.swift" -o "$TMP/check"
"$TMP/check"
swiftc -O -swift-version 5 "$ROOT/App/ArtStudioNative.swift" "$ROOT/App/StickerArtKernel.swift" "$ROOT/App/StickerArtStrokeBounds.swift" "$ROOT/scripts/art-kernel-check.swift" -o "$TMP/kernel-check"
"$TMP/kernel-check"

swiftc -O -whole-module-optimization -swift-version 5 "$ROOT/App/ArtStudioNative.swift" "$ROOT/scripts/art-studio-native-check.swift" -o "$TMP/art-studio-check"
"$TMP/art-studio-check"
