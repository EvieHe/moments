#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$ROOT/scripts/performance-page-journal-check.swift" "$WORK/main.swift"
swiftc "$ROOT/App/JournalPageEditLog.swift" "$WORK/main.swift" -o "$WORK/check"
"$WORK/check"
