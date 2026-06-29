---
name: WhatsApp AI Bot Setup
overview: "Implement the complete WhatsApp lead qualification and scheduling system from [WhatsApp AI Bot n8n Setup.md](WhatsApp AI Bot n8n Setup.md): Docker stack (PostgreSQL, Redis, n8n, Evolution API), Redis message debounce, Claude qualification, Cal.com booking, Airtable CRM, and daily owner reports — starting from an empty repo with no external accounts configured yet."
todos:
  - id: scaffold
    content: Create docker-compose.yml, .env.example, .gitignore, and n8n/workflows/ directory
    status: completed
  - id: docker-up
    content: Deploy Postgres + Redis, then n8n + Evolution API; verify health and first-login
    status: completed
  - id: external-accounts
    content: Create Anthropic, Airtable (with CRM table), Cal.com accounts; configure ngrok tunnel for WEBHOOK_URL
    status: completed
  - id: evolution-whatsapp
    content: Create Evolution instance, scan QR, configure MESSAGES_UPSERT webhook to n8n
    status: completed
  - id: debounce-workflow
    content: Build and import Redis debounce workflow; test rapid multi-message consolidation
    status: completed
  - id: claude-qualification
    content: Add Claude HTTP node with JSON schema output, prompt caching, and conversation history in Redis
    status: completed
  - id: airtable-crm
    content: Wire Airtable upsert by phone number with qualification field mapping
    status: completed
  - id: calcom-scheduling
    content: Implement slot fetch, conversational slot offer, booking POST, and session state in Redis
    status: completed
  - id: daily-report
    content: "Build scheduled workflow: Airtable daily search → format summary → WhatsApp to owner"
    status: completed
  - id: e2e-test
    content: Run full end-to-end validation checklist across all integration points
    status: completed
isProject: false
---

# WhatsApp AI Bot — Full Implementation Plan

## Current state

The repo contains only [`WhatsApp AI Bot n8n Setup.md`](WhatsApp AI Bot n8n Setup.md). No infrastructure, env files, or n8n workflows exist yet.

## Target architecture

```mermaid
flowchart LR
    subgraph whatsapp [WhatsApp]
        User[User]
    end

    subgraph docker [Docker app_network]
        Evolution[EvolutionAPI]
        n8n[n8n]
        Redis[Redis]
        Postgres[PostgreSQL]
    end

    subgraph external [External SaaS]
        Claude[Anthropic Claude]
        Cal[Cal.com]
        Airtable[Airtable CRM]
    end

    User -->|messages| Evolution
    Evolution -->|MESSAGES_UPSERT webhook| n8n
    n8n --> Redis
    n8n --> Postgres
    n8n --> Claude
    n8n --> Cal
    n8n --> Airtable
    n8n -->|send reply| Evolution
    Evolution --> User
    Cal -->|booking callbacks via tunnel| n8n
```

## Phase 0 — Prerequisites and project scaffolding

**Host requirements (Windows):**
- Docker Desktop with WSL2 backend enabled
- Allocate at least 4 GB RAM to Docker (2 GB n8n + 1 GB Postgres + Redis headroom)
- A dedicated WhatsApp test number (recommended before production use)

**Create repo files:**

| File | Purpose |
|------|---------|
| [`docker-compose.yml`](docker-compose.yml) | Full stack from MD Section 9 (Postgres 16, Redis 7, n8n, Evolution API v2.3.7) |
| [`.env.example`](.env.example) | Documented template for all secrets |
| [`.env`](.env) | Local secrets (gitignored) |
| [`.gitignore`](.gitignore) | Exclude `.env`, volumes, local data |
| [`n8n/workflows/`](n8n/workflows/) | Importable workflow JSON files |

**`.env` variables to generate/configure:**

```env
POSTGRES_USER=n8n
POSTGRES_PASSWORD=<random>
POSTGRES_DB=n8n
N8N_ENCRYPTION_KEY=<random 32+ chars>
EVOLUTION_API_KEY=<random admin key>
# Added for workflows (not in compose, used in n8n credentials):
ANTHROPIC_API_KEY=
AIRTABLE_PAT=
AIRTABLE_BASE_ID=
AIRTABLE_TABLE_ID=
CAL_API_KEY=
CAL_EVENT_TYPE_ID=
OWNER_WHATSAPP_NUMBER=
```

**Important networking rules from the MD:**
- Inside Docker: use service hostnames (`redis`, `postgres`, `n8n`, `evolution_api`) — never `localhost`
- Host access: `127.0.0.1:5678` (n8n), `127.0.0.1:8080` (Evolution API)
- Evolution webhook URL: `http://n8n:5678/webhook/evolution-inbound`

---

## Phase 1 — Deploy infrastructure backbone

1. Copy `.env.example` → `.env` and fill Postgres/Evolution/n8n encryption keys
2. Run `docker compose up -d postgres redis` and wait for Postgres healthcheck to pass (~60s)
3. Run `docker compose up -d n8n evolution_api`
4. Verify:
   - n8n UI at `http://localhost:5678` — create owner account on first visit
   - Evolution API at `http://localhost:8080`

**n8n first-boot config:**
- Confirm community packages env vars are active (`N8N_COMMUNITY_PACKAGES_ENABLED=true`)
- Install community node: `n8n-nodes-evolution-api` (or equivalent from MD references)
- Add **Redis credential** in n8n pointing to `redis:6379` (no password in default compose)

---

## Phase 2 — External account setup (manual, before workflows)

Since no API keys exist yet, create accounts and keys in this order:

### Anthropic (Claude)
1. Create account at [console.anthropic.com](https://console.anthropic.com)
2. Generate API key under Settings → API Keys
3. Store in n8n as HTTP Header Auth credential:
   - `x-api-key`: your key
   - Additional header `anthropic-version`: `2023-06-01`

### Airtable CRM
1. Create a base with table schema from MD Section 7:

| Field | Type |
|-------|------|
| Phone Number | Phone |
| Lead Name | Single line text |
| Company | Single line text |
| Status | Single select (Qualified, Pending, Unqualified) |
| Lead Score | Number |
| Conversation Summary | Long text |
| Last Interaction | Date/Time |

2. Create PAT at [airtable.com/create/tokens](https://airtable.com/create/tokens) with scopes: `data.records:read`, `data.records:write`, `schema.bases:read`
3. Note `AIRTABLE_BASE_ID` and table ID for n8n node

### Cal.com
1. Create account and an event type (consultation/meeting)
2. Generate API key (prefix `cal_` or `cal_live_`) from Security settings
3. Note `eventTypeId` for slot queries and bookings
4. API calls require header `cal-api-version: 2026-02-25` (or latest supported per [Cal.com v2 docs](https://cal.com/docs/api-reference/v2/introduction))

### Public webhook tunnel (required for Cal.com callbacks)
- Install [ngrok](https://ngrok.com) or Cloudflare Tunnel
- Expose n8n: `ngrok http 5678`
- Update n8n env `WEBHOOK_URL` to the tunnel URL and restart n8n container

---

## Phase 3 — Evolution API + WhatsApp linking

1. Create WhatsApp instance via POST `http://localhost:8080/instance/create`:

```json
{
  "instanceName": "lead_booking_agent",
  "qrcode": true,
  "integration": "WHATSAPP-BAILEYS"
}
```

Header: `apikey: <EVOLUTION_API_KEY>`

2. Scan QR code from response with WhatsApp → Linked Devices
3. Verify connection: GET `/instance/connectionState/lead_booking_agent`
4. Configure webhook via POST `/webhook/set/lead_booking_agent`:

```json
{
  "webhook": {
    "enabled": true,
    "url": "http://n8n:5678/webhook/evolution-inbound",
    "byEvents": false,
    "base64": false,
    "events": ["MESSAGES_UPSERT"]
  }
}
```

5. Smoke test: send a WhatsApp message and confirm n8n webhook receives payload with `data.message.conversation`, `sender`, and `pushName`

---

## Phase 4 — Redis debounce workflow (critical path)

Build/import workflow: **`n8n/workflows/01-whatsapp-redis-debounce.json`**

Based on MD Section 12 boilerplate, extended with the full Redis pattern from Section 5:

```mermaid
sequenceDiagram
    participant WA as WhatsApp
    participant Evo as EvolutionAPI
    participant n8n as n8n
    participant Redis as Redis

    WA->>Evo: Message fragment 1
    Evo->>n8n: Webhook trigger
    n8n->>Redis: RPUSH buffer + SET last_ts
    n8n->>n8n: Wait 5-10s
    WA->>Evo: Message fragment 2
    Evo->>n8n: New webhook execution
    n8n->>Redis: Overwrite last_ts
    Note over n8n: First execution: ts mismatch → stop
    n8n->>n8n: Wait 5-10s
    Note over n8n: Second execution: ts match → win
    n8n->>Redis: LRANGE buffer, DEL keys
    n8n->>n8n: Consolidate text → downstream
```

**Node sequence:**
1. **Webhook** — path `evolution-inbound`, POST
2. **Set/Config** — `minWords=3`, `waitLong=10`, `waitShort=20`
3. **Code** — extract `sender`, message text, compute `waitSeconds`, set `current_ts`
4. **Redis Push** — append `{text, timestamp}` to `buffer:whatsapp:<sender>`
5. **Redis Set** — `last_ts:<sender>` = `current_ts`
6. **Wait** — dynamic seconds from step 3
7. **Redis Get** — read `last_ts:<sender>`
8. **IF** — `last_ts == current_ts` (only winner proceeds)
9. **Redis Get Range** — read full buffer list
10. **Code: Consolidate** — join messages with newlines, output `combined_message` + `sender`
11. **Redis Delete** — clear buffer and last_ts keys

**Test criteria:** Send 3 rapid WhatsApp messages ("Hello" / "Are you available?" / "I need a quote") → exactly **one** consolidated payload proceeds past the IF node.

---

## Phase 5 — Claude lead qualification workflow

Extend debounce output into workflow: **`n8n/workflows/02-lead-qualification-claude.json`** (or merge into single workflow)

**HTTP Request → Anthropic `/v1/messages`:**
- Model: `claude-3-5-haiku-20241022` (cost-effective for qualification)
- System prompt: lead qualification persona + strict JSON schema:

```json
{
  "qualified": boolean,
  "reason": "string",
  "lead_name": "string",
  "company": "string",
  "lead_score": number,
  "conversation_summary": "string",
  "intent": "qualify|schedule|general"
}
```

- Enable prompt caching: add `cache_control: {"type": "ephemeral"}` on the system block
- Parse Claude response with a **Code** node (strip markdown fences if present)

**Conversation memory:** Store last N turns per sender in Redis (`history:whatsapp:<sender>`) — append user message + assistant reply after each response cycle.

**Outbound reply:** HTTP POST to Evolution API send-text endpoint with qualified/unqualified conversational response generated by Claude (second Claude call or same call with `reply_text` in schema).

---

## Phase 6 — Airtable CRM upsert

After Claude qualification, add **Airtable** node (Create or Update / upsert):

- **Match key:** Phone Number = WhatsApp sender (normalized E.164)
- **Map fields** from Claude JSON: Lead Name, Company, Status, Lead Score, Conversation Summary, Last Interaction = now
- **Branch logic:**
  - `qualified=true` → Status = "Qualified", proceed to scheduling
  - `qualified=false` → Status = "Unqualified", send polite decline via WhatsApp, stop

---

## Phase 7 — Cal.com scheduling flow

Triggered when Claude detects scheduling intent (`intent=schedule` or user confirms a time):

1. **GET** `https://api.cal.com/v2/slots?eventTypeId=<id>&startTime=<ISO>&endTime=<ISO>&timeZone=Africa/Lagos`
   - Headers: `Authorization: Bearer <key>`, `cal-api-version: 2026-02-25`
2. **Code/Claude** — format top 3–5 slots into natural WhatsApp reply
3. Send slot options to user via Evolution API
4. On user confirmation (detected in next debounced message cycle):
   - **POST** `https://api.cal.com/v2/bookings` with attendee object (name, email, phone, timezone) and `location.type: "phone"`
5. Send booking confirmation + Cal.com `uid` back to user via WhatsApp
6. Update Airtable Status → "Scheduled" (add to single-select options)

**State tracking:** Use Redis key `session:<sender>` to track conversation phase (`qualifying` → `offering_slots` → `confirming_booking`) so multi-turn scheduling works across debounced messages.

---

## Phase 8 — Daily owner report workflow

Separate workflow: **`n8n/workflows/03-daily-lead-report.json`**

1. **Schedule Trigger** — daily at 22:00 `Africa/Lagos`
2. **Airtable Search** — formula: `CREATED_TIME() = TODAY()` (or Last Interaction = today)
3. **Code** — format summary: count, lead names, scores, statuses
4. **Evolution API Send Text** — POST to `OWNER_WHATSAPP_NUMBER`

---

## Phase 9 — End-to-end validation checklist

| Step | Action | Expected result |
|------|--------|-----------------|
| 1 | `docker compose ps` | All 4 services healthy/running |
| 2 | Send single WhatsApp message | One debounced execution, one Claude call |
| 3 | Send 3 rapid messages | One consolidated execution |
| 4 | Qualification message | Airtable record created/updated |
| 5 | Request booking | Cal.com slots returned in WhatsApp |
| 6 | Confirm slot | Booking created, confirmation sent |
| 7 | Wait for schedule trigger | Owner receives daily summary |

---

## Recommended file structure after implementation

```
wa_ai_bot/
├── .env.example
├── .env                    (gitignored)
├── .gitignore
├── docker-compose.yml
├── WhatsApp AI Bot n8n Setup.md
└── n8n/
    └── workflows/
        ├── 01-whatsapp-redis-debounce.json
        ├── 02-lead-qualification-claude.json   (or merged master workflow)
        └── 03-daily-lead-report.json
```

---

## Risks and mitigations

- **WhatsApp ban risk:** Use unofficial Baileys via Evolution API — keep to test number first; avoid bulk/spam patterns
- **Shared Postgres DB:** n8n and Evolution API share one database per the MD compose — monitor table growth; split databases later if needed
- **n8n Wait node:** Requires n8n execution data retention; ensure workflow uses "Wait" correctly in self-hosted mode (may need `EXECUTIONS_MODE=regular` default)
- **Cal.com external callbacks:** Won't work without tunnel + updated `WEBHOOK_URL`
- **Secret rotation:** Losing `N8N_ENCRYPTION_KEY` invalidates all stored n8n credentials — back up `.env`
