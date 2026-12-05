#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp "$ROOT/scripts/notebook-density-check.swift" "$TMP/main.swift"
swiftc "$ROOT/App/NotebookDensity.swift" "$TMP/main.swift" -o "$TMP/check"
"$TMP/check"
