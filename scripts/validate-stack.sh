#!/usr/bin/env bash
# Validate Docker stack health and service endpoints.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$ROOT_DIR"

if [[ -f .env ]]; then
  # shellcheck disable=SC1091
  source .env
fi

PASS=0
FAIL=0

check() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "[PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "[FAIL] $name"
    FAIL=$((FAIL + 1))
  fi
}

echo "==> Docker container status"
docker compose ps
echo

check "Postgres accepting connections" docker exec postgres_db pg_isready -U "${POSTGRES_USER:-n8n}" -d "${POSTGRES_DB:-n8n}"
check "Redis PING" docker exec redis_cache redis-cli ping
check "n8n UI reachable" curl -sf -o /dev/null "http://127.0.0.1:5678/healthz"
check "Evolution API reachable" curl -sf -o /dev/null "http://127.0.0.1:8080/"

if [[ -n "${EVOLUTION_API_KEY:-}" ]]; then
  STATE="$(curl -s "http://127.0.0.1:8080/instance/connectionState/${EVOLUTION_INSTANCE:-lead_booking_agent}" \
    -H "apikey: ${EVOLUTION_API_KEY}" 2>/dev/null || echo '{}')"
  if echo "$STATE" | grep -qi 'open\|connected'; then
    echo "[PASS] Evolution WhatsApp instance connected"
    PASS=$((PASS + 1))
  else
    echo "[WARN] Evolution instance not connected yet — run scripts/setup-evolution.sh and scan QR"
    echo "       Response: $STATE"
  fi
fi

echo
echo "==> Environment variables (required for full bot)"
for var in ANTHROPIC_API_KEY AIRTABLE_PAT AIRTABLE_BASE_ID CAL_API_KEY CAL_EVENT_TYPE_ID OWNER_WHATSAPP_NUMBER; do
  if [[ -n "${!var:-}" ]]; then
    echo "[SET]  $var"
  else
    echo "[MISS] $var — see docs/EXTERNAL_ACCOUNTS_SETUP.md"
  fi
done

echo
echo "Results: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
