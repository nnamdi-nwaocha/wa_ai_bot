#!/usr/bin/env bash
# Import n8n workflows from n8n/workflows/ via REST API.
# Requires n8n owner account — set N8N_API_KEY from Settings > API in n8n UI.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
WORKFLOW_DIR="$ROOT_DIR/n8n/workflows"

N8N_URL="${N8N_URL:-http://127.0.0.1:5678}"
N8N_API_KEY="${N8N_API_KEY:-}"

if [[ -z "$N8N_API_KEY" ]]; then
  echo "Set N8N_API_KEY (n8n Settings > API > Create API Key) then re-run."
  echo "Example: N8N_API_KEY=... bash scripts/import-workflows.sh"
  exit 1
fi

for file in "$WORKFLOW_DIR"/*.json; do
  name="$(basename "$file")"
  echo "==> Importing $name"
  payload="$(python3 - "$file" <<'PY'
import json, sys
with open(sys.argv[1], encoding='utf-8') as f:
    wf = json.load(f)
for key in ('id', 'versionId', 'meta', 'tags', 'pinData', 'triggerCount', 'updatedAt'):
    wf.pop(key, None)
print(json.dumps(wf))
PY
)"
  curl -sS -X POST "$N8N_URL/api/v1/workflows" \
    -H "X-N8N-API-KEY: $N8N_API_KEY" \
    -H "Content-Type: application/json" \
    -d "$payload" | python3 -m json.tool 2>/dev/null || true
  echo
done

echo "Done. Open n8n UI, connect credentials (Redis Local, Anthropic API, Airtable PAT, Cal.com API), then activate workflows."
