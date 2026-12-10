#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swiftc -O -whole-module-optimization -swift-version 5 "$ROOT/App/ArtStudioNative.swift" "$ROOT/scripts/art-studio-native-check.swift" -o "$TMP/art-studio-check"
"$TMP/art-studio-check"
