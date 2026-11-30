#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bin=$(mktemp -d)
trap 'rm -rf "$bin"' EXIT
flags=()
if [[ "$(uname)" == Linux ]]; then
  include=$(pkg-config --variable=includedir sqlite3)
  mkdir -p "$bin/SQLite3"
  printf 'module SQLite3 [system] { header "%s/sqlite3.h" link "sqlite3" export * }\n' "$include" > "$bin/SQLite3/module.modulemap"
  flags=(-I "$bin/SQLite3")
fi
swiftc ${flags[@]+"${flags[@]}"} ../../Moments/JournalInteractionCore.swift ../../Moments/JournalPersistence.swift ../../Moments/JournalLegacyPlanner.swift main.swift -lsqlite3 -o "$bin/check"
"$bin/check"
