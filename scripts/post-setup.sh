#!/usr/bin/env bash
# Post-import setup: create Redis credential, activate workflows, re-run Evolution webhook.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$ROOT_DIR"

# shellcheck disable=SC1091
source .env 2>/dev/null || true

N8N_URL="${N8N_URL:-http://127.0.0.1:5678}"
OWNER_EMAIL="${N8N_OWNER_EMAIL:-admin@localhost.local}"
OWNER_PASSWORD="${N8N_OWNER_PASSWORD:-ChangeMe123!}"

echo "==> Import workflows into n8n container"
docker cp n8n/workflows/. n8n_app:/tmp/workflows/
docker exec n8n_app sh -c 'for f in /tmp/workflows/*.json; do n8n import:workflow --input="$f" 2>/dev/null || true; done'

echo "==> Activate workflows"
docker exec n8n_app sh -c '
  n8n update:workflow --id=a1000001-0001-4001-8001-000000000001 --active=true 2>/dev/null || true
  n8n update:workflow --id=a2000002-0002-4002-8002-000000000002 --active=true 2>/dev/null || true
  n8n update:workflow --id=a3000003-0003-4003-8003-000000000003 --active=true 2>/dev/null || true
'

echo "==> Reconfigure Evolution webhook (n8n must be reachable on app_network)"
bash scripts/setup-evolution.sh

echo
echo "Next manual steps:"
echo "1. Open $N8N_URL and sign in ($OWNER_EMAIL)"
echo "2. Create credentials: Redis Local (redis:6379), Anthropic API, Airtable PAT, Cal.com API"
echo "3. Open each workflow and assign credentials to Redis/HTTP nodes"
echo "4. Run: bash scripts/test-debounce.sh"
