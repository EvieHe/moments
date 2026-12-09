#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bin=$(mktemp -d)
trap 'rm -rf "$bin"' EXIT
swiftc ../../Moments/JournalInteractionCore.swift main.swift -o "$bin/check"
"$bin/check"
