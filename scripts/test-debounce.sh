#!/usr/bin/env bash
# Simulate rapid WhatsApp messages to test Redis debounce consolidation.
# Requires the debounce-test or master webhook workflow to be active in n8n.
set -euo pipefail

WEBHOOK_URL="${1:-http://127.0.0.1:5678/webhook/evolution-inbound-debounce-test}"
SENDER="${2:-2348000000001}"

send_msg() {
  local text="$1"
  curl -sS -X POST "$WEBHOOK_URL" \
    -H "Content-Type: application/json" \
    -d "{
      \"event\": \"messages.upsert\",
      \"instance\": \"lead_booking_agent\",
      \"sender\": \"$SENDER\",
      \"data\": {
        \"key\": { \"remoteJid\": \"${SENDER}@s.whatsapp.net\", \"fromMe\": false, \"id\": \"test-$(date +%s%N)\" },
        \"message\": { \"conversation\": \"$text\" },
        \"pushName\": \"Test User\"
      }
    }" >/dev/null
  echo "Sent: $text"
}

echo "Firing 3 rapid messages to $WEBHOOK_URL"
send_msg "Hello"
sleep 1
send_msg "Are you available?"
sleep 1
send_msg "I need a quote"

echo
echo "Check n8n Executions — only ONE winning run should reach Consolidate Buffer after ~10-20s."
