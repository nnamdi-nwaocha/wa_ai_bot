#!/usr/bin/env bash
# Create or reconnect Evolution API WhatsApp instance, save QR, configure webhook.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

if [[ -f "$ROOT_DIR/.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT_DIR/.env"
fi

API_KEY="${EVOLUTION_API_KEY:-admin_secret_key}"
INSTANCE="${EVOLUTION_INSTANCE:-lead_booking_agent}"
BASE_URL="${EVOLUTION_BASE_URL:-http://localhost:8080}"
WEBHOOK_URL="${EVOLUTION_WEBHOOK_URL:-http://n8n:5678/webhook/evolution-inbound}"

PYTHON=""
for cmd in py -3 python3 python; do
  if command -v "$cmd" >/dev/null 2>&1; then
    PYTHON="$cmd"
    break
  fi
done

save_qr_from_json() {
  local payload="$1"
  local label="$2"
  if [[ -z "$PYTHON" ]]; then
    echo "Warning: Python not found — QR image not saved. Raw JSON is in scripts/evolution-*-response.json"
    return 0
  fi
  "$PYTHON" - "$SCRIPT_DIR" "$payload" "$label" <<'PY'
import base64, json, sys
out_dir, raw, label = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    data = json.loads(raw)
except json.JSONDecodeError:
    sys.exit(0)

def find_qr(obj):
    if not isinstance(obj, dict):
        return None
    for key in ("base64", "qrcode"):
        val = obj.get(key)
        if isinstance(val, str) and val:
            return val
        if isinstance(val, dict):
            nested = val.get("base64")
            if nested:
                return nested
    nested = obj.get("qrcode")
    if isinstance(nested, dict) and nested.get("base64"):
        return nested["base64"]
    data_obj = obj.get("data")
    if isinstance(data_obj, dict):
        return find_qr(data_obj)
    return None

qr = find_qr(data)
if not qr:
    print(f"No QR in {label} response (may already be connected).")
    sys.exit(0)
if qr.startswith("data:image"):
    qr = qr.split(",", 1)[1]
with open(f"{out_dir}/qr-code.png", "wb") as f:
    f.write(base64.b64decode(qr))
print(f"QR code saved to {out_dir}/qr-code.png — scan with WhatsApp > Linked Devices")
PY
}

instance_exists() {
  curl -sS "$BASE_URL/instance/fetchInstances" \
    -H "apikey: $API_KEY" | grep -q "\"name\":\"$INSTANCE\""
}

connection_state() {
  curl -sS "$BASE_URL/instance/connectionState/$INSTANCE" \
    -H "apikey: $API_KEY"
}

is_connected() {
  local state
  state="$(connection_state)"
  echo "$state" | grep -qiE '"state"\s*:\s*"open"|"connectionStatus"\s*:\s*"open"'
}

echo "==> Evolution API setup"
echo "    Base URL:  $BASE_URL"
echo "    Instance:  $INSTANCE"
echo "    Webhook:   $WEBHOOK_URL"
echo

echo "==> Checking current connection state..."
STATE_RESPONSE="$(connection_state)"
echo "$STATE_RESPONSE" | tee "$SCRIPT_DIR/evolution-connection-state.json"
echo

if is_connected <<<"$STATE_RESPONSE"; then
  echo "Instance is already connected — skipping QR."
else
  QR_RESPONSE=""

  if instance_exists; then
    echo "==> Instance exists — fetching reconnect QR via /instance/connect..."
    QR_RESPONSE="$(curl -sS "$BASE_URL/instance/connect/$INSTANCE" \
      -H "apikey: $API_KEY")"
    echo "$QR_RESPONSE" | tee "$SCRIPT_DIR/evolution-connect-response.json"
    save_qr_from_json "$QR_RESPONSE" "connect"
  else
    echo "==> Creating new WhatsApp instance..."
    QR_RESPONSE="$(curl -sS -X POST "$BASE_URL/instance/create" \
      -H "apikey: $API_KEY" \
      -H "Content-Type: application/json" \
      -d "{\"instanceName\":\"$INSTANCE\",\"qrcode\":true,\"integration\":\"WHATSAPP-BAILEYS\"}")"
    echo "$QR_RESPONSE" | tee "$SCRIPT_DIR/evolution-create-response.json"

    if echo "$QR_RESPONSE" | grep -qi 'already in use'; then
      echo "==> Create rejected (name in use) — falling back to /instance/connect..."
      QR_RESPONSE="$(curl -sS "$BASE_URL/instance/connect/$INSTANCE" \
        -H "apikey: $API_KEY")"
      echo "$QR_RESPONSE" | tee "$SCRIPT_DIR/evolution-connect-response.json"
    fi
    save_qr_from_json "$QR_RESPONSE" "create/connect"
  fi
  echo
fi

echo "==> Configuring webhook..."
curl -sS -X POST "$BASE_URL/webhook/set/$INSTANCE" \
  -H "apikey: $API_KEY" \
  -H "Content-Type: application/json" \
  -d "{
    \"webhook\": {
      \"enabled\": true,
      \"url\": \"$WEBHOOK_URL\",
      \"byEvents\": false,
      \"base64\": false,
      \"events\": [\"MESSAGES_UPSERT\"]
    }
  }" | tee "$SCRIPT_DIR/evolution-webhook-response.json"
echo

echo "==> Final connection state..."
connection_state | tee "$SCRIPT_DIR/evolution-connection-state.json"
echo

echo "Done."
if ! is_connected <<<"$(cat "$SCRIPT_DIR/evolution-connection-state.json")"; then
  echo "1. Open scripts/qr-code.png and scan with WhatsApp > Linked Devices."
  echo "2. Re-check: curl -s $BASE_URL/instance/connectionState/$INSTANCE -H \"apikey: $API_KEY\""
else
  echo "WhatsApp is connected. Send a test message to verify n8n receives it."
fi
