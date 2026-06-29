# External Accounts Setup

Complete these steps before activating the main n8n workflows. After each step, add values to your `.env` file and restart n8n:

```bash
docker compose restart n8n
```

## 1. Anthropic (Claude)

1. Sign up at [console.anthropic.com](https://console.anthropic.com)
2. Go to **Settings → API Keys → Create Key**
3. Copy the key into `.env`:

   ```
   ANTHROPIC_API_KEY=sk-ant-...
   ```

4. In n8n, create an **HTTP Header Auth** credential named `Anthropic API`:
   - Header name: `x-api-key`
   - Header value: your API key
5. Workflows also send header `anthropic-version: 2023-06-01` (already configured in workflow nodes)

## 2. Airtable CRM

1. Create a base with a table named **Leads** (or set `AIRTABLE_TABLE_NAME` in `.env`)
2. Add these fields:

   | Field Name           | Type            | Options                              |
   |----------------------|-----------------|--------------------------------------|
   | Phone Number         | Phone number    | Primary match key for upsert         |
   | Lead Name            | Single line text|                                      |
   | Company              | Single line text|                                      |
   | Status               | Single select   | Qualified, Pending, Unqualified, Scheduled |
   | Lead Score           | Number          |                                      |
   | Conversation Summary | Long text       |                                      |
   | Last Interaction     | Date and time   |                                      |

3. Create a Personal Access Token at [airtable.com/create/tokens](https://airtable.com/create/tokens)
   - Scopes: `data.records:read`, `data.records:write`, `schema.bases:read`
   - Access: your Leads base only

4. Add to `.env`:

   ```
   AIRTABLE_PAT=pat...
   AIRTABLE_BASE_ID=app...
   AIRTABLE_TABLE_NAME=Leads
   ```

5. In n8n, create an **Airtable Personal Access Token** credential named `Airtable CRM`

## 3. Cal.com

1. Create account at [cal.com](https://cal.com)
2. Create an event type (e.g. "Consultation", 30 min)
3. Go to **Settings → Developer → API Keys** and create a key
4. Note your **Event Type ID** from the event type settings URL or API
5. Add to `.env`:

   ```
   CAL_API_KEY=cal_live_...
   CAL_EVENT_TYPE_ID=123456
   ```

## 4. Public webhook tunnel (Cal.com callbacks)

For local development, expose n8n with ngrok:

```bash
ngrok http 5678
```

Copy the HTTPS URL (e.g. `https://abc123.ngrok-free.app`) and update `.env`:

```
WEBHOOK_URL=https://abc123.ngrok-free.app/
```

Restart n8n:

```bash
docker compose restart n8n
```

## 5. Owner WhatsApp number (daily reports)

Set the E.164 number that receives daily lead summaries (digits only, no `+`):

```
OWNER_WHATSAPP_NUMBER=2348000000000
```

## 6. n8n credentials checklist

After importing workflows from `n8n/workflows/`, connect these credentials in the n8n UI:

| Credential name   | Type                          | Host / notes                    |
|-------------------|-------------------------------|---------------------------------|
| Redis Local       | Redis                         | Host: `redis`, Port: `6379`     |
| Anthropic API     | HTTP Header Auth              | Header: `x-api-key`             |
| Airtable CRM      | Airtable Personal Access Token| Your PAT                        |

Workflows use `$env.*` for Evolution API, Cal.com, and Airtable base IDs — ensure `.env` values are loaded via `docker-compose.yml`.

## 7. Import and activate workflows

Run the automated setup (recommended):

```bash
bash scripts/setup-all.sh
```

Or manually:

1. Open n8n at [http://localhost:5678](http://localhost:5678)
2. Sign in with `admin@localhost.local` / `ChangeMe123!` (from `.env`)
3. **Workflows → Import from File** — import:
   - `01-whatsapp-redis-debounce.json` (optional debounce test)
   - `02-whatsapp-lead-bot-master.json` (main bot)
   - `03-daily-lead-report.json` (scheduled reports)
4. Run `py -3 scripts/configure-n8n-credentials.py` to wire credentials
5. Publish workflows: stop n8n, run `docker compose run --rm --entrypoint n8n n8n publish:workflow --id=<workflow-id>`, start n8n
6. **Activate** workflows
7. Run Evolution setup: `bash scripts/setup-evolution.sh`
8. Test debounce: `bash scripts/test-debounce.sh`
