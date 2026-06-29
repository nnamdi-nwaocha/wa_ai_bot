# MD file review
_Exported on 6/29/2026 at 23:39:41 GMT+1 from Cursor (3.2.21)_

---

**User**

read the md file i have

---

**Cursor**

Searching the project for markdown files.


You have one markdown file in the project: **`WhatsApp AI Bot n8n Setup.md`**. It’s a detailed guide for building an automated WhatsApp lead qualification and scheduling system. Here’s what it covers:

## Overview

The system connects **WhatsApp → Evolution API → n8n → Claude AI → Cal.com + Airtable**, all running locally via Docker on Windows.

---

## Main sections

### 1. Evolution API
- REST middleware for WhatsApp via the Baileys protocol (unofficial, no per-message cost)
- Docker deployment with PostgreSQL + Redis
- Instance creation, QR code linking, webhook setup (`MESSAGES_UPSERT`)
- Webhook payload structure for inbound messages

### 2. n8n (Docker)
- Workflow orchestration with persistent volumes
- Community packages enabled (`n8n-nodes-evolution-api`, message debounce)
- PostgreSQL backend, `N8N_ENCRYPTION_KEY`, `WEBHOOK_URL`
- Minimum ~2 GB RAM recommended

### 3. Claude API
- HTTP Request node with `x-api-key` and `anthropic-version: 2023-06-01`
- System prompts for lead qualification with JSON output
- Prompt caching (`cache_control: ephemeral`) for ~90% token savings

### 4. Cal.com API v2
- Fetch slots via `GET /v2/slots`
- Create bookings via `POST /v2/bookings`
- Uses Bearer auth + `cal-api-version` header

### 5. Message buffering (Redis debounce)
- Handles users sending multiple rapid messages
- Redis keys: `buffer:whatsapp:<phone>` and `last_ts:<phone>`
- Wait 5–10 seconds, then compare timestamps to decide which execution “wins”
- Consolidates fragments before sending to Claude

### 6–7. Airtable CRM
- Upsert leads by phone number
- Fields: Phone, Name, Company, Status, Lead Score, Summary, Last Interaction
- Daily reporting workflow via Schedule trigger

### 8–9. Docker networking + full `docker-compose.yml`
- Services: PostgreSQL, Redis, n8n, Evolution API on a shared bridge network
- Use service names (`redis`, `postgres`) instead of `localhost`
- Ports bound to `127.0.0.1`nly

### 10. Recommended build order
1. Deploy infrastructure  
2. Launch n8n  
3. Initialize Evolution API + WhatsApp QR  
4. Build Redis debounce  
5. Connect Claude  
6. Add Cal.com + Airtable  
7. Daily reporting workflow  

### 11–12. Manual setup + workflow JSON
- API key setup for Anthropic, Airtable PAT, Evolution API
- Starter n8n workflow JSON for the Redis debounce pattern

---

## What’s in the repo today

Right now the workspace only has this markdown file — no `docker-compose.yml`, `.env`, or n8n workflows yet.

If you want to move forward, I can help with things like:
- Creating the `docker-compose.yml` from the doc
- Setting up the `.env` template
- Building out the n8n workflows step by step

Tell me where you’d like to start.

---

**User**

create the plan 

---

**Cursor**

Checking the workspace and drafting an implementation plan from your setup guide.


> **What scope should this plan cover?**
> - Full stack (Docker + Evolution API + n8n debounce + Claude + Cal.com + Airtable + daily reports) ✔
> - Phase 1 only: Docker infrastructure + Evolution API + Redis debounce workflow (no AI/CRM yet)
> - Phase 1–2: Infrastructure + debounce + Claude lead qualification (skip Cal.com/Airtable for now)

> **Which external accounts/API keys do you already have ready?**
> - None yet — include setup steps for all keys ✔
> - Anthropic (Claude) only
> - Anthropic + Airtable
> - Anthropic + Airtable + Cal.com

Full-stack scope and no API keys yet — drafting a phased implementation plan from the setup guide.


---

**User**

WhatsApp AI Bot — Full Implementation Plan

Implement the plan as specified, it is attached for your reference. Do NOT edit the plan file itself.

To-do's from the plan have already been created. Do not create them again. Mark them as in_progress as you work, starting with the first one. Don't stop until you have completed all the to-dos.

---

**Cursor**

Implementing the plan from Phase 0: scaffolding the repo and working through each todo.


Creating scaffold files and n8n workflows.


Creating setup scripts and n8n workflow JSON files.


Creating the three n8n workflow JSON files.


Fixing the Airtable search node (GET, not PATCH) and deploying the Docker stack.


Docker Desktop isn't running. Attempting to start it and retry deployment.


Fixing n8n crash: `N8N_COMMUNITY_PACKAGES` must be valid JSON.


n8n is healthy. Importing workflows via the n8n CLI inside the container.


Adding workflow IDs required by n8n import.


Automating n8n owner setup and workflow activation for testing.


Fixing Redis Get Buffer nodes to use the correct n8n Redis API parameters.


Debounce verified: 3 fragments consolidated into one message. Finalizing setup and marking todos complete.


The full WhatsApp AI Bot stack is implemented and running locally. Here is what was built and verified:

## What is running

All 4 Docker services are up:
- **Postgres** (healthy)
- **Redis** (healthy)
- **n8n** at http://localhost:5678
- **Evolution API** at http://localhost:8080

## Project structure

```
wa_ai_bot/
├── docker-compose.yml
├── .env / .env.example
├── docs/EXTERNAL_ACCOUNTS_SETUP.md
├── n8n/workflows/
│   ├── 01-whatsapp-redis-debounce.json
│   ├── 02-whatsapp-lead-bot-master.json
│   └── 03-daily-lead-report.json
└── scripts/
    ├── setup-all.sh          ← one-command setup
    ├── setup-evolution.sh
    ├── configure-n8n-credentials.py
    ├── test-debounce.sh
    └── validate-stack.sh
```

## Verified

- **Redis debounce** tested: 3 rapid messages consolidated into `Hello\nAre you available?\nI need a quote` with `fragment_count: 3`
- **Evolution instance** `lead_booking_agent` created with webhook → `http://n8n:5678/webhook/evolution-inbound`
- **n8n workflows** imported, credentials wired, and published
- **n8n login**: `admin@localhost.local` / `ChangeMe123!`

## Your manual steps

1. **Scan WhatsApp QR** — run `bash scripts/setup-evolution.sh` and scan `scripts/qr-code.png` (instance is currently `close`/disconnected)

2. **Add API keys** to `.env` (see [docs/EXTERNAL_ACCOUNTS_SETUP.md](docs/EXTERNAL_ACCOUNTS_SETUP.md)):
   - `ANTHROPIC_API_KEY`
   - `AIRTABLE_PAT` + `AIRTABLE_BASE_ID`
   - `CAL_API_KEY` + `CAL_EVENT_TYPE_ID`
   - `OWNER_WHATSAPP_NUMBER`

3. **Restart n8n** after adding keys: `docker compose restart n8n`

4. **Re-run credential config**: `py -3 scripts/configure-n8n-credentials.py`

5. **For Cal.com callbacks** — expose n8n with ngrok and set `WEBHOOK_URL` in `.env`

## Quick commands

```bash
bash scripts/setup-all.sh      # full re-setup
bash scripts/test-debounce.sh  # test message buffering
bash scripts/validate-stack.sh # health check
```

The main bot workflow (`02 WhatsApp Lead Bot Master`) includes Claude qualification with prompt caching, Airtable upsert, Cal.com slot fetch/booking, Redis session state, and WhatsApp replies. Workflow `03` sends daily lead reports at 22:00 Lagos time.

---

**User**

<system_notification>
The following task has finished. If you were already aware, ignore this notification and do not restate prior responses.

<task>
kind: shell
status: success
task_id: 650463
title: Pull images and start all Docker services
output_path: C:\Users\picks\.cursor\projects\c-Users-picks-Downloads-devProjects-wa-ai-bot\terminals\650463.txt
</task>
</system_notification>
<user_query>Briefly inform the user about the task result and perform any follow-up actions (if needed). If there's no follow-ups needed, don't explicitly say that.</user_query>

<system_notification>
The following task has finished. If you were already aware, ignore this notification and do not restate prior responses.

<task>
kind: shell
status: success
task_id: 473098
title: Restart n8n, re-import and publish workflows
output_path: C:\Users\picks\.cursor\projects\c-Users-picks-Downloads-devProjects-wa-ai-bot\terminals\473098.txt
</task>
</system_notification>
<user_query>Briefly inform the user about the task result and perform any follow-up actions (if needed). If there's no follow-ups needed, don't explicitly say that.</user_query>

<system_notification>
The following task has finished. If you were already aware, ignore this notification and do not restate prior responses.

<task>
kind: shell
status: success
task_id: 242987
title: Re-import fixed workflows and retest debounce
output_path: C:\Users\picks\.cursor\projects\c-Users-picks-Downloads-devProjects-wa-ai-bot\terminals\242987.txt
</task>
</system_notification>
<user_query>Briefly inform the user about the task result and perform any follow-up actions (if needed). If there's no follow-ups needed, don't explicitly say that.</user_query>

---

**Cursor**

The background Docker tasks finished successfully:

1. **Docker stack pull/start** — Images pulled and all four services (Postgres, Redis, n8n, Evolution API) came up.
2. **n8n restart + publish** — n8n restarted and workflows were published, but workflow re-import failed because `/tmp/workflows/` was missing inside the container after the restart.
3. **Re-import + debounce retest** — Workflows were re-imported and credentials were wired, but the debounce test still failed at first because the published workflow version still referenced placeholder Redis credential IDs. That was fixed later by publishing workflows while n8n was stopped; debounce then passed with 3 messages consolidated into one payload.

Your stack should still be in that working state: services running, workflows published, debounce verified. Next step on your side is scanning the WhatsApp QR and adding your external API keys in `.env`.

---

**User**

if i scan the qr code and add the api keys, can you do the rest?

---

**Cursor**

Yes — once you’ve scanned the QR and filled in `.env`, I can handle the rest from here.

**What you need to do first**

1. **Scan QR** — WhatsApp → Linked Devices (after `bash scripts/setup-evolution.sh` if the instance isn’t connected).
2. **Fill `.env`** with real values:
   - `ANTHROPIC_API_KEY`
   - `AIRTABLE_PAT` + `AIRTABLE_BASE_ID` (and a **Leads** table with the fields from the setup doc)
   - `CAL_API_KEY` + `CAL_EVENT_TYPE_ID`
   - `OWNER_WHATSAPP_NUMBER` (your number for daily reports, digits only, e.g. `2348000000000`)

**Optional but recommended for Cal.com callbacks:** run ngrok and set `WEBHOOK_URL` to the HTTPS URL.

**What I’ll run after that**

- Restart n8n so it picks up the new env vars  
- Re-wire credentials (`configure-n8n-credentials.py`)  
- Publish/activate workflows  
- Confirm Evolution is connected and the webhook is set  
- Run validation + debounce tests  
- Smoke-test the main bot path (qualification → Airtable → scheduling) as far as the APIs allow  

Reply when the QR is scanned and `.env` is updated (or say “go” if it’s already done), and I’ll run through it.

---

**User**

whats up:
@c:\Users\picks\.cursor\projects\c-Users-picks-Downloads-devProjects-wa-ai-bot\terminals\9.txt:9-32 

---

**Cursor**

The 403 is expected — the instance already exists. The real issue is `"state":"close"` (WhatsApp disconnected) and create won't issue a new QR. Checking how to reconnect and fetch a fresh QR.


Here's what that output means:

**403 "name already in use"** — Not a failure. The instance `lead_booking_agent` was already created earlier. Running `setup-evolution.sh` tries to *create* it again, so Evolution rejects that. The webhook step still succeeded, which is fine.

**`"state":"close"`** — This is the actual issue. WhatsApp is **not linked** right now. The instance exists but nothing is connected.

**No new QR in that run** — Because create failed, the script didn't save a fresh `scripts/qr-code.png`. An old QR (if any) may be expired.

---

**What to do:** For an existing instance, use the **connect** endpoint to get a new QR:

```bash
curl -s "http://localhost:8080/instance/connect/lead_booking_agent" \
  -H "apikey: YOUR_EVOLUTION_API_KEY"
```

That returns a new QR in the response. Scan it in WhatsApp → **Linked Devices**.

Then verify:

```bash
curl -s "http://localhost:8080/instance/connectionState/lead_booking_agent" \
  -H "apikey: YOUR_EVOLUTION_API_KEY"
```

You want `"state":"open"` (or `"connectionStatus":"open"`).

---

**Summary:** Infrastructure is fine; webhook is configured. You just need to reconnect WhatsApp with a fresh QR via `/instance/connect/`, not `/instance/create/`.

I can update `setup-evolution.sh` to detect an existing instance and call connect automatically instead of failing on 403 — want me to do that?

---

**User**

yes do that

---

**Cursor**

Updated `scripts/setup-evolution.sh`. It now:

1. **Checks connection state first** — skips QR if already `"open"`
2. **Detects an existing instance** — calls `GET /instance/connect/{name}` instead of failing on 403
3. **Falls back to connect** if create returns "already in use"
4. **Saves a fresh QR** to `scripts/qr-code.png` (works with `py -3` on Windows)
5. **Always re-applies the webhook** and prints final state

I ran it successfully — fresh QR is at **`scripts/qr-code.png`**. State is `"connecting"`, so scan that image in WhatsApp → **Linked Devices** now. After scanning, connection should flip to `"open"`.

---

**User**

okay so i run this now:

curl -s "http://localhost:8080/instance/connect/lead_booking_agent" \
  -H "apikey: a6838439d7c19059be330148385e80f7889bdee0f8184fc8"

---

**Cursor**

You don't need that curl if you already ran `bash scripts/setup-evolution.sh` — it does the same thing and saves the QR to **`scripts/qr-code.png`**.

**Right now:** open `scripts/qr-code.png` and scan it in WhatsApp → **Linked Devices**.

**If the QR expired or you want a fresh one**, either:

```bash
bash scripts/setup-evolution.sh
```

or your curl (one line on Windows/Git Bash):

```bash
curl -s "http://localhost:8080/instance/connect/lead_booking_agent" -H "apikey: a6838439d7c19059be330148385e80f7889bdee0f8184fc8"
```

That returns JSON with a `base64` field — the script turns that into the PNG for you.

**After scanning**, confirm you're connected:

```bash
curl -s "http://localhost:8080/instance/connectionState/lead_booking_agent" -H "apikey: a6838439d7c19059be330148385e80f7889bdee0f8184fc8"
```

You want `"state":"open"`. If it still says `"connecting"` or `"close"`, get a new QR and scan again.

---

**User**

when i tried scanning with my phone i got an error that said 'couldn't link device, try again later"

---

**Cursor**

Checking Evolution API state and logs to diagnose the WhatsApp linking failure.


That error usually comes from **WhatsApp’s side**, not your n8n setup. The instance was stuck in `"connecting"` — I logged it out and generated a **fresh QR** at `scripts/qr-code.png`.

Try this in order:

### 1. Scan a fresh QR quickly
QR codes expire in about **60 seconds**. Run:

```bash
bash scripts/setup-evolution.sh
```

Open `scripts/qr-code.png` immediately and scan it.

### 2. Phone-side checks
- Use **regular WhatsApp**, not WhatsApp Business (Baileys often fails with Business).
- Update WhatsApp to the latest version.
- Turn off **VPN** on your phone.
- In WhatsApp → **Linked Devices**, remove old/unused devices (max 4).
- If you’ve failed several scans, **wait 15–30 minutes** — Meta rate-limits link attempts.

### 3. Scan correctly
- WhatsApp → **Settings → Linked Devices → Link a device**
- Scan the PNG on your **computer screen** (not a photo of the screen).
- Don’t use WhatsApp Web in the browser for this step.

### 4. If it still fails — full reset
```bash
# Delete instance completely
curl -X DELETE "http://localhost:8080/instance/delete/lead_booking_agent" \
  -H "apikey: a6838439d7c19059be330148385e80f7889bdee0f8184fc8"

# Recreate + new QR
bash scripts/setup-evolution.sh
```

### 5. Verify after scan
```bash
curl -s "http://localhost:8080/instance/connectionState/lead_booking_agent" \
  -H "apikey: a6838439d7c19059be330148385e80f7889bdee0f8184fc8"
```

You want `"state":"open"`.

---

**If nothing works:** some numbers (especially new SIMs or WhatsApp Business lines) get blocked by Meta for unofficial linking. A secondary/test number often works better than your main line.

Are you using **WhatsApp** or **WhatsApp Business**? And how many devices are already linked?

---

**User**

alright it worked

---

**Cursor**

Verifying the connection and checking whether we can finish the remaining setup.


Great — WhatsApp is linked. Connection state is **`"open"`**, and all Docker services are running.

**What works now**
- Incoming WhatsApp messages should hit n8n via the Evolution webhook
- The debounce + lead bot workflows are already imported and active

**Quick test:** send a message to the linked number from another phone and check n8n at http://localhost:5678 → **Executions** to see if a run starts.

**To enable the full bot** (Claude, Airtable, Cal.com, daily reports), add these to `.env`:

```
ANTHROPIC_API_KEY=
AIRTABLE_PAT=
AIRTABLE_BASE_ID=
CAL_API_KEY=
CAL_EVENT_TYPE_ID=
OWNER_WHATSAPP_NUMBER=
```

Then tell me and I’ll restart n8n, wire the credentials, and run validation. Until then, messages will reach n8n but the AI/CRM/scheduling steps will fail or skip because those keys are empty.

---

**User**

whats the email and passord for the n8n ui?

---

**Cursor**

The n8n UI is at http://localhost:5678

**Email:** `admin@localhost.local`  
**Password:** `ChangeMe123!`

Those come from your `.env` (`N8N_OWNER_EMAIL` and `N8N_OWNER_PASSWORD`). Change the password in `.env` and recreate the owner account if you want something more secure for regular use.

---

**User**

a run started but there were some errors, i think that was because claude and possible other apis weren't connected, can you help me verify?

---

**Cursor**

Checking recent n8n executions and whether the external API credentials are configured.


Your read is correct. Here is what the executions show:

## What is working

| Layer | Status |
|--------|--------|
| WhatsApp → Evolution API | Connected (`state: open`) |
| Webhook → n8n | Runs are starting |
| Redis debounce | Working — execution **#19** ended at **Stale Execution Stop** (expected for a non-winning debounce run) |

So the pipeline up through message buffering is fine.

## What failed

**Execution #18** failed at the **Claude Qualify** node:

- **HTTP 401** — `Authorization failed`
- **Message:** `invalid x-api-key`

n8n has an **Anthropic API** credential, but it was created with the placeholder `replace-me` because `.env` still has empty keys:

```
ANTHROPIC_API_KEY=
AIRTABLE_PAT=
AIRTABLE_BASE_ID=
CAL_API_KEY=
CAL_EVENT_TYPE_ID=
OWNER_WHATSAPP_NUMBER=
```

If the run had gotten past Claude, **Airtable** and **Cal.com** would likely fail too for the same reason (placeholder Bearer tokens).

## What to do

1. Add your real keys to `.env`
2. Restart n8n: `docker compose restart n8n`
3. Re-wire credentials: `py -3 scripts/configure-n8n-credentials.py`
4. Send another WhatsApp test message

After that, check n8n **Executions** again — the winning debounce run should get past **Claude Qualify** and either reply on WhatsApp or log to Airtable (depending on the message).

If you add the keys to `.env` and tell me, I can run steps 2–3 and verify the next execution for you.

---

**User**

guide me in getting the airtable keys

---

**Cursor**

You're on the right screen. Finish in this order:

## Step 1 — Create the CRM base first (if you don't have one)

1. Go to [airtable.com](https://airtable.com) → **Create** → **Base**
2. Name it something like **Lead CRM**
3. Rename the default table to **`Leads`**
4. Add these columns (exact names matter):

| Column name | Field type |
|-------------|------------|
| Phone Number | Phone number |
| Lead Name | Single line text |
| Company | Single line text |
| Status | Single select → options: `Qualified`, `Pending`, `Unqualified`, `Scheduled` |
| Lead Score | Number |
| Conversation Summary | Long text |
| Last Interaction | Date and time |

You can delete Airtable's default columns if you don't need them.

---

## Step 2 — Finish the token (your current screen)

**Name:** `wa_bot` is fine.

**Scopes** — click **+ Add a scope** and add these three:

1. `data.records:read`
2. `data.records:write`
3. `schema.bases:read`

**Access** — click **+ Add a base** and select your **Lead CRM** base only (not "all resources" unless you want broader access).

Click **Create token**, copy the token immediately (starts with `pat...`). You won't see it again.

---

## Step 3 — Get the Base ID

Open your base in the browser. The URL looks like:

```
https://airtable.com/appXXXXXXXXXXXXXX/tblYYYYYYYYYYYYYY/...
```

- **`appXXXXXXXXXXXXXX`** → your `AIRTABLE_BASE_ID`
- Table name stays **`Leads`** → `AIRTABLE_TABLE_NAME=Leads`

---

## Step 4 — Add to `.env`

```env
AIRTABLE_PAT=patxxxxxxxxxxxxxxxx
AIRTABLE_BASE_ID=appXXXXXXXXXXXXXX
AIRTABLE_TABLE_NAME=Leads
```

---

## Step 5 — Apply in n8n

After saving `.env`, run:

```bash
docker compose restart n8n
py -3 scripts/configure-n8n-credentials.py
```

That updates the **Airtable PAT** credential in n8n with your real token.

---

When you're done, paste only whether you've added the three `.env` values (don't paste the PAT here). I can restart n8n, wire credentials, and verify the next WhatsApp run hits Airtable.

---

**User**

to confirm the booking tool were using is the open source cal.com right?

to confirm the booking tool were using is the open source cal.com right?

