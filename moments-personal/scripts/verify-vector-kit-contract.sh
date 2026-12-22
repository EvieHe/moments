#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp "$ROOT/scripts/vector-kit-contract-check.swift" "$TMP/main.swift"
swiftc "$ROOT/App/EditorV3Geometry.swift" "$ROOT/App/VectorKitPlanner.swift" "$ROOT/App/TemplateStickerTrim.swift" "$TMP/main.swift" -o "$TMP/check"
"$TMP/check" "$ROOT/App/VectorKitResources"

python3 "$ROOT/scripts/verify-decoration-supplement.py" "$ROOT"
