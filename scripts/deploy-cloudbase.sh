#!/usr/bin/env bash
set -euo pipefail

ENV_ID="${CLOUDBASE_ENV_ID:-moments1-d0ginpt1r80945f2c}"

if [[ -z "${CLOUDBASE_API_KEY:-}" ]]; then
  echo "CLOUDBASE_API_KEY is required" >&2
  exit 1
fi

npm install -g @cloudbase/cli@latest
npm install --omit=dev --prefix backend/functions/moments-api
chmod +x backend/functions/moments-api/scf_bootstrap

tcb login --cloudbase-api-key "$CLOUDBASE_API_KEY" -e "$ENV_ID"

echo "Applying PostgreSQL migrations..."
tcb db pg migration up -e "$ENV_ID"

echo "Deploying moments-api..."
tcb fn deploy moments-api --force --yes -e "$ENV_ID"

echo "CloudBase deployment finished."
