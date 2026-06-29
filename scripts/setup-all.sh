#!/usr/bin/env bash
# Full local setup: import workflows, configure credentials, publish, Evolution webhook.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# shellcheck disable=SC1091
source .env 2>/dev/null || true

echo "==> Import workflows"
docker cp n8n/workflows/. n8n_app:/tmp/workflows/
docker exec n8n_app sh -c 'for f in /tmp/workflows/*.json; do n8n import:workflow --input="$f"; done'

echo "==> Configure credentials and activate (creates owner if needed)"
if ! curl -sf -X POST http://127.0.0.1:5678/rest/login \
  -H "Content-Type: application/json" \
  -d "{\"emailOrLdapLoginId\":\"${N8N_OWNER_EMAIL:-admin@localhost.local}\",\"password\":\"${N8N_OWNER_PASSWORD:-ChangeMe123!}\"}" >/dev/null 2>&1; then
  curl -sf -X POST http://127.0.0.1:5678/rest/owner/setup \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"${N8N_OWNER_EMAIL:-admin@localhost.local}\",\"firstName\":\"Admin\",\"lastName\":\"User\",\"password\":\"${N8N_OWNER_PASSWORD:-ChangeMe123!}\"}" >/dev/null || true
fi
py -3 scripts/configure-n8n-credentials.py

echo "==> Publish workflow versions (n8n must be stopped)"
docker compose stop n8n
docker compose run --rm --entrypoint n8n n8n publish:workflow --id=a1000001-0001-4001-8001-000000000001
docker compose run --rm --entrypoint n8n n8n publish:workflow --id=a2000002-0002-4002-8002-000000000002
docker compose run --rm --entrypoint n8n n8n publish:workflow --id=a3000003-0003-4003-8003-000000000003
docker compose up -d n8n

echo "==> Evolution API instance + webhook"
bash scripts/setup-evolution.sh

echo
echo "Setup complete."
echo "  n8n UI:      http://localhost:5678 (${N8N_OWNER_EMAIL:-admin@localhost.local})"
echo "  Scan QR:     scripts/qr-code.png (if WhatsApp not connected)"
echo "  Test debounce: bash scripts/test-debounce.sh"
echo "  Validate:    bash scripts/validate-stack.sh"
