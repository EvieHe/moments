#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .local-models
dest=.local-models/u2netp.onnx
tmp="$dest.partial"
trap 'rm -f "$tmp"' EXIT
curl -fL --retry 2 https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx -o "$tmp"
python3 - "$tmp" <<'PY'
import hashlib,sys
p=sys.argv[1]
b=open(p,'rb').read()
assert hashlib.md5(b).hexdigest()=='8e83ca70e441ab06c318d82300c84806', 'unexpected model digest'
print('model bytes:',len(b),'sha256:',hashlib.sha256(b).hexdigest())
PY
mv "$tmp" "$dest"
echo "Developer-only fixture: $dest"
