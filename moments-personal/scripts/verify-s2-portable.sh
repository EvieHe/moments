#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$ROOT/scripts/performance-decode-ticket-check.swift" "$WORK/main.swift"
swiftc -swift-version 5 -O "$ROOT/App/JournalDecodeTicket.swift" "$WORK/main.swift" -o "$WORK/check"
"$WORK/check"
