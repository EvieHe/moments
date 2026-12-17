#!/usr/bin/env bash
set -euo pipefail
# Called from wechat/. Server-only artifact; never include client data or environment files.
sha="${1:?40-char commit}"
[[ "$sha" =~ ^[a-f0-9]{40}$ ]]
for f in server/*.cjs; do node --check "$f"; done
node --test tests/server.test.cjs
mkdir -p dist
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -czf "dist/$sha.tgz" server package.json ops/isolated
(cd dist && sha256sum "$sha.tgz" > "$sha.sha256")
