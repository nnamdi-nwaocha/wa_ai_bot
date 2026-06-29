# **Architecture and Deployment of an Automated WhatsApp Lead Qualification and Scheduling System**

## **1\. Evolution API Complete Setup**

The Evolution API functions as a robust, production-ready REST API middleware layer designed to interface directly with WhatsApp via the unofficial Baileys protocol1. Unlike the official WhatsApp Cloud API, which enforces strict 24-hour conversational pricing windows, requires Meta Business Manager verification, and mandates pre-approved templated messaging, the Evolution API emulates the WhatsApp Web application protocol1. This emulator approach enables programmatic access to multi-media messaging, group management, and real-time interaction capabilities at zero marginal per-message cost, rendering it highly effective for rapid prototyping and deployment environments1.  
Operating the Evolution API via Docker is the universally recommended deployment pattern, as it cleanly isolates the Node.js runtime and its dependencies1. While lightweight instances can operate on SQLite, utilizing PostgreSQL is the definitive architectural standard for production environments2. PostgreSQL prevents database corruption during high-concurrency message ingestion and allows the API to manage multiple session instances simultaneously. Furthermore, Redis is strongly recommended as a caching layer to manage background connection initialization and to handle state tracking during QR code generation workflows2.

### **Initialization and Authentication**

To initialize a connection, the host system must submit a POST request to the instance creation endpoint. Evolution API relies on dual-tier authentication: a global API key (AUTHENTICATION\_API\_KEY) for administrative tasks and specific instance tokens generated dynamically for messaging operations2.  
Creating an instance via the REST API involves targeting /instance/create with the global API key supplied in the HTTP header:

JSON  
{  
  "instanceName": "lead\_booking\_agent",  
  "qrcode": true,  
  "integration": "WHATSAPP-BAILEYS"  
}

This request provisions the session environment and returns a Base64-encoded QR code. Scanning this code with a host WhatsApp mobile application securely links the API server to the phone number3. A successful connection can subsequently be verified by querying the GET /instance/connectionState/lead\_booking\_agent endpoint8.

### **Webhook Configuration and Payload Structures**

In an automated system, polling the API for new messages is highly inefficient and resource-intensive. Instead, Evolution API utilizes an event-driven webhook architecture to push data to the external orchestrator4. Webhooks must be explicitly configured to route inbound message events to the n8n logic layer. The critical event for lead qualification workflows is MESSAGES\_UPSERT, which fires instantaneously when a new message is received9.

| Configuration Parameter | Type | Description |
| :---- | :---- | :---- |
| url | String | The exact HTTP/HTTPS endpoint destination for the webhook payload. |
| byEvents | Boolean | If true, appends the specific event name to the URL path. |
| base64 | Boolean | If true, media files (audio/images) are encoded directly into the payload. |
| events | Array | Specifies which events trigger the webhook (e.g., \["MESSAGES\_UPSERT"\]). |

Configuring the webhook is executed via a POST request to /webhook/set/lead\_booking\_agent:

JSON  
{  
  "webhook": {  
    "enabled": true,  
    "url": "http://n8n:5678/webhook/evolution-inbound",  
    "byEvents": false,  
    "base64": false,  
    "events": \[  
      "MESSAGES\_UPSERT"  
    \]  
  }  
}

The payload structure delivered to the specified URL contains deeply nested JSON objects encompassing the sender's Jabber ID, the raw text payload, and message timestamps10.

JSON  
{  
  "event": "messages.upsert",  
  "instance": "lead\_booking\_agent",  
  "data": {  
    "key": {  
      "remoteJid": "2348000000000@s.whatsapp.net",  
      "fromMe": false,  
      "id": "3EB0XXXXX"  
    },  
    "message": {  
      "conversation": "I would like to schedule a consultation."  
    },  
    "messageTimestamp": 1709550600,  
    "pushName": "Prospective Client"  
  },  
  "date\_time": "2026-06-29T10:30:00.000Z",  
  "sender": "2348000000000"  
}

This webhook architecture guarantees that the automation framework acts strictly in response to real-time events, forming the ingestion layer for downstream natural language processing10.

## **2\. n8n Local Docker Setup**

Deploying n8n as the centralized orchestration engine on a local Windows machine through Docker Desktop requires strict adherence to volume persistence and environment variable configurations11. Because Docker Desktop on Windows utilizes the WSL2 (Windows Subsystem for Linux) backend, containerized memory is inherently volatile and is erased upon container termination or redeployment12. Consequently, mapping a Docker volume to the internal /home/node/.n8n path is mandatory to permanently retain workflow definitions, execution histories, and encrypted credentials11.  
n8n offers extensive configuration flexibility via environment variables. To integrate external community nodes, such as the n8n-nodes-evolution-api or n8n-nodes-message-debounce packages, the environment must explicitly authorize community extensions by setting the variable N8N\_COMMUNITY\_PACKAGES\_ENABLED=true15. Furthermore, defining N8N\_UNVERIFIED\_PACKAGES\_ENABLED=true ensures that independently maintained extensions from the npm registry can be safely resolved and utilized inside the workflow canvas without halting the application runtime17. Alternatively, community packages can be managed declaratively by setting N8N\_COMMUNITY\_PACKAGES\_MANAGED\_BY\_ENV=true and supplying a JSON array of required packages, ensuring precise version control17.

### **Security and Database Architecture**

While local testing setups often default to n8n's embedded SQLite database, a production-grade deployment handling synchronous webhook bursts must utilize a PostgreSQL backend5. The database tracks active execution threads and manages encrypted credential storage. Secure execution mandates the initialization of a robust, randomized N8N\_ENCRYPTION\_KEY variable prior to the first boot sequence6. Failure to supply or properly retain this key results in the permanent loss of all stored authentication credentials if the container is recreated or migrated19.  
Because external API webhooks (such as the payload returns from Cal.com) must traverse the network environment to reach the orchestrator, n8n's WEBHOOK\_URL variable must be correctly defined19. When deployed entirely within a local Docker virtual network for testing internal triggers from Evolution API, defining WEBHOOK\_URL=http://localhost:5678/ is sufficient22. However, for n8n to successfully process callbacks from external SaaS applications on the public internet, the local instance must be exposed using a tunneling service (e.g., ngrok or Cloudflare Tunnels), and the WEBHOOK\_URL must be updated to reflect the active tunnel domain14.

### **Hardware Resource Constraints**

Docker deployments must allocate adequate hardware resources to prevent Out-Of-Memory (OOM) termination. n8n executes workflows in memory; thus, parsing large JSON arrays from Airtable or processing extensive conversation histories from Claude can spike RAM consumption23. A minimum allocation of 2 GB of RAM and 1 vCPU is recommended for the n8n container, while PostgreSQL requires an additional 500 MB to 1 GB of RAM to sustain high-throughput write-ahead log operations efficiently24.

## **3\. Claude API Integration in n8n**

Integrating Anthropic's Claude models into an n8n pipeline requires precise parameterization to leverage advanced natural language reasoning, structured data formatting, and token cost optimization techniques26. While n8n features built-in LangChain and AI Agent nodes, maintaining absolute control over header injection and cache manipulation frequently mandates raw REST API connections utilizing the HTTP Request node28.  
When utilizing the HTTP Request node to interact with Anthropic's endpoints directly at https://api.anthropic.com/v1/messages, authentication circumvents standard HTTP Basic Auth or Bearer tokens. Instead, the connection must explicitly declare an x-api-key header containing the active API key and a strictly formatted anthropic-version header, currently locked to 2023-06-0131.

### **System Prompt Engineering and Lead Qualification**

Claude operates natively with extensive context windows, allowing organizations to inject exhaustive lead qualification rubrics directly into the system prompt33. Effective prompt architecture defines the specific conversational persona, the disqualification parameters, and the mandatory JSON output schemas27. By commanding the model to evaluate conversational transcripts against rigid metrics—such as firmographic fit, timeline urgency, and budget indicators—the model acts deterministically, generating programmatically reliable JSON responses detailing the lead's viability33.  
To force a structured output via the HTTP node, the payload is configured as follows:

JSON  
{  
  "model": "claude-3-5-haiku-20241022",  
  "max\_tokens": 1024,  
  "system": "You are a highly analytical lead qualification agent. Evaluate the user's intent. Output exclusively valid JSON matching the exact schema: {\\"qualified\\": boolean, \\"reason\\": \\"string\\"}.",  
  "messages": \[  
    {  
      "role": "user",  
      "content": "I need to book a consultation regarding my enterprise database migration project next month."  
    }  
  \]  
}

This ensures that downstream nodes (such as the Cal.com slot fetcher or Airtable CRM logger) receive predictable variables without markdown formatting anomalies33.

### **Prompt Caching Mechanisms**

For autonomous agents responding dynamically to ongoing WhatsApp conversations, repetitively submitting the identical multi-kilobyte system prompt upon every interaction incurs significant compounding token costs28. Anthropic's Prompt Caching protocol reduces these expenses by temporarily caching immutable prompt prefixes on their infrastructure37.  
To enable this within n8n workflows built upon HTTP Requests, engineers append a cache\_control object defined as {"type": "ephemeral"} to the system prompt or tool definition arrays.

| Caching Mechanism | Standard Input Token Cost | Cached Read Token Cost | Cost Reduction |
| :---- | :---- | :---- | :---- |
| **No Caching** | $3.00 / 1M tokens | N/A | 0% |
| **Initial Cache Write** | $3.75 / 1M tokens | N/A | \-25% (Premium) |
| **Subsequent Reads** | N/A | $0.30 / 1M tokens | **90% Savings** |

Claude natively caches the payload for five minutes; subsequent interactions within that window read from the cache at a massive discount, and continuous engagement refreshes the Time-to-Live (TTL) automatically39. If developers prefer utilizing the default n8n AI Agent nodes where custom header injection is restricted, external proxy middleware, such as an Autocache Docker container, can transparently intercept traffic and inject the required caching headers into the request payload en route to Anthropic28.

## **4\. Cal.com API**

The scheduling component of the architecture relies heavily on the Cal.com API v2, an upgraded interface that significantly restructures how data is ingested and retrieved compared to legacy systems42. The v2 API introduces mandatory header requirements for strict versioning control and enhanced data formatting schemas, enforcing adherence to the cal-api-version header (specifically 2026-02-25, 2026-05-01, or similar supported ISO 8601 strings) for all interactions42.  
Authentication against Cal.com utilizes the Authorization: Bearer \<token\> header, employing an API key generated from the Cal.com security settings dashboard (prefixed with cal\_ or cal\_live\_)45. The integration sequence relies on two discrete programmatic actions: fetching available time slots to present to the WhatsApp user, and executing the booking transaction when the user confirms their selection.

### **Retrieving Slot Availability**

To retrieve real-time slot availability, n8n executes an HTTP GET request to the /v2/slots endpoint46. The query parameters require the specific eventTypeId, bounded time parameters (startTime and endTime) formatted precisely as ISO 8601 strings, and an explicit timeZone declaration46.

HTTP  
GET https://api.cal.com/v2/slots?eventTypeId=123\&startTime=2026-08-01T00:00:00Z\&endTime=2026-08-07T00:00:00Z\&timeZone=Africa/Lagos

The response payload is delivered as an object mapping respective dates to arrays of localized start times48. Claude is designed to parse this payload within the n8n environment and subsequently propose the next optimal meeting times dynamically within the natural language flow of the WhatsApp conversation49.

### **Executing the Booking**

Upon user affirmation of a selected time slot, n8n executes a POST request to the /v2/bookings endpoint44. The payload schema underwent substantial restructuring in the v2 API. Most notably, the system shifted from generic attribute arrays to a strictly typed attendee object, and discarded the requirement to calculate an end time, as it now inherits duration rules natively from the parent event type43.

| Cal.com Element | v1 API Implementation | v2 API Implementation |
| :---- | :---- | :---- |
| **Authentication** | Query Parameter (?apiKey=) | Header (Authorization: Bearer) |
| **Required Headers** | None | cal-api-version (e.g., 2026-02-25) |
| **User Data Object** | responses | attendee |
| **Time Format** | start and end required | start only (end is calculated) |
| **Location Field** | { "value": "phone" } | { "type": "phone" } |

The minimum required JSON payload to successfully schedule a session is detailed below:

JSON  
{  
  "start": "2026-08-13T09:00:00Z",  
  "eventTypeId": 123,  
  "attendee": {  
    "name": "Amina Balogun",  
    "email": "amina.b@example.com",  
    "timeZone": "Africa/Lagos",  
    "phoneNumber": "+2348000000000",  
    "language": "en"  
  },  
  "location": {  
    "type": "phone"  
  }  
}

Cal.com evaluates this request, provisions the calendar event across synced organizational calendars, generates the required conferencing bridges, and returns a unique booking uid43. n8n utilizes this confirmation payload to instruct Claude to draft a final outbound WhatsApp response finalizing the lead engagement.

## **5\. Message Buffering The Hard Part**

Architecting automated conversational agents on WhatsApp exposes a critical flaw in asynchronous webhook ingestion: users routinely fragment their thoughts across multiple consecutive messages (e.g., "Hello," followed three seconds later by "Are you available?" and finally "I need a quote")50. If an n8n workflow executes instantly upon receiving the first webhook trigger, the system will erroneously process each fragment independently52. This spawns simultaneous concurrent workflows that trip over each other, yielding compounding, chaotic API calls to Claude, destroying the conversational context, and resulting in robotic, fragmented outbound responses51.  
To overcome this structural limitation, system architects employ the "Message Debounce" pattern, utilizing Redis as an ultra-fast, volatile storage layer55. The debounce pattern establishes an intentional waiting buffer to intercept, aggregate, and consolidate consecutive text strings belonging to a single user session before advancing to the primary AI logic51.

### **The Redis Debounce Logic Flow**

When the Evolution API webhook triggers n8n, the workflow immediately extracts the sender's identifier (the WhatsApp remoteJid or phone number) and generates a current server timestamp (referred to as myTs).

1. **Storage and Timestamping:** A Redis node intercepts the payload and appends the message content into a persistent list array keyed exclusively to that user, e.g., buffer:whatsapp:\<phone\_number\>57.  
2. **State Overwrite:** Simultaneously, the workflow updates a distinct Redis key, last\_ts:\<phone\_number\>, with the exact timestamp of this specific execution run (myTs), overwriting any previous value46.  
3. **The Wait Cycle:** The workflow enters an n8n Wait node, halting execution for a configurable period, typically 5 to 10 seconds50.  
4. **The Critical Comparison Check:** Upon emerging from the Wait node, the execution retrieves the current value of last\_ts:\<phone\_number\> from Redis. The workflow queries an IF node: *Does the timestamp stored in Redis match the internal timestamp recorded at the start of this specific execution?*  
   \[cite: 46\]

If a user transmitted a second message during the 10-second wait window, that newly spawned execution run will have overwritten the last\_ts value in Redis with a newer timestamp46. Consequently, when the original execution performs its comparison, the timestamps will mismatch. The IF node evaluates as False, immediately terminating the stale execution thread gracefully46.  
Conversely, if the 10-second window elapses with no new inbound traffic, the user has ceased typing. The final execution run's timestamp perfectly matches the Redis state. The IF node evaluates as True, signaling that this execution has "won" the race condition46. The workflow then extracts the entire list array from buffer:whatsapp:\<phone\_number\>, concatenates the fragments into a single unified string (e.g., separating fragments by newline characters), purges the Redis keys to clear the state, and advances the consolidated block of text downstream to the Claude API51.

## **6\. Complete End-to-End Build Tutorials**

Mastering the intersection of localized WhatsApp APIs, no-code orchestration, prompt engineering, and stateful database tracking requires referencing comprehensive community documentation. The provided resources outline the nuanced implementations of deploying multi-agent architectures that simulate natural conversational capabilities. Developers routinely rely on visual tutorials illustrating UI node mapping, combined with architectural breakdowns handling specific infrastructure layers (such as Redis caching variables and external database synchronization). These materials provide the theoretical glue connecting the disjointed endpoints outlined in the previous sections.

## **7\. Airtable Integration**

Airtable functions as the centralized CRM database within this architecture, logging the structured outputs extracted by the AI and monitoring the progression of prospect qualification35. After Claude qualifies a lead during a conversation, n8n invokes an Airtable "Create or Update" node (an upsert operation). To authorize this connection, developers must generate an Airtable Personal Access Token (PAT) explicitly granted the data.records:read, data.records:write, and schema.bases:read permission scopes59.  
The targeted table demands precise column schema mapping to accommodate the varying data types generated by the conversational agent. The schema structure inherently contains:

| Airtable Field Name | Field Type | Purpose |
| :---- | :---- | :---- |
| **Phone Number** | Phone number | Primary identifier and deduplication key |
| **Lead Name** | Single line text | Extracted entity from conversation |
| **Company** | Single line text | Extracted organization details |
| **Status** | Single select | Qualitative tag (e.g., Qualified, Pending, Unqualified) |
| **Lead Score** | Number | 0-100 metric calculated by Claude |
| **Conversation Summary** | Long text | Synthesized transcript summary |
| **Last Interaction** | Date/Time | Timestamp tracking engagement cadence |

Because every WhatsApp user interacts asynchronously and repeatedly, the n8n logic relies on the sender's phone number as the unique identifier constraint. The workflow evaluates if the phone number already exists in the base; if it does, the system gracefully updates the "Conversation Summary" or escalates the intent status. If the number is absent, it provisions an entirely new record, ensuring that CRM deduplication logic is natively respected without creating disparate entries59.

### **Automated Reporting Workflows**

Real-time notification saturation can overwhelm business operators, rendering single-event alerts counterproductive. The architectural solution shifts away from per-lead notifications toward a batched daily reporting cadence executed by a secondary n8n workflow operating entirely asynchronously60.  
An n8n Schedule trigger initiates execution universally at a predefined time, such as 22:00 local time62. The workflow invokes an Airtable "Search" node configured with a precise formula filter evaluating records where the condition CREATED\_TIME() \= TODAY() evaluates as true62. A Code node iterates over the retrieved arrays and dynamically generates a formatted text payload, summarizing aggregate inquiry volume, lead names, and qualification scores62. Ultimately, an HTTP Request node executes a POST operation back to the Evolution API, pushing the generated text string directly to the business owner’s personal WhatsApp number. This provides high-visibility situational awareness completely external from the CRM platform itself60.

## **8\. Docker Networking Local Setup**

Coordinating four distinct, complex container environments—PostgreSQL, Redis, n8n, and Evolution API—demands rigid internal networking conventions. In a unified Docker Compose architecture, these components communicate over a user-defined bridge network, abstracting them away from the host machine's external network layer while exposing only mandatory ports19.  
A highly prevalent misconfiguration involves containers attempting to contact auxiliary services at localhost6. For example, if the Evolution API environment declares CACHE\_REDIS\_URI=redis://localhost:6379, the API checks its own isolated container network layer, failing to discover the distinct Redis instance6. Because Docker’s internal DNS resolution maps container names to active IP addresses seamlessly, environment variables must reference literal service names6. Consequently, Redis connection strings must utilize the explicit URI structure redis://redis:6379, and the Evolution API PostgreSQL database bindings must be formulated as postgresql://user:password@postgres:5432/database6.  
Furthermore, security hardening advises binding exposed ports exclusively to the localhost interface of the host operating system. Mapping "127.0.0.1:5678:5678" inside the docker-compose file ensures that the n8n application interface bypasses external internet exposure, forcing administrators to access the dashboard solely from the host terminal or a secure tunneling service routing directly to localhost25. This architecture is equally relevant to the Evolution API, protecting the unauthenticated management endpoints.

## **9\. The Complete docker-compose.yml**

To deploy the comprehensive technology stack reliably in a single focused session, administrators utilize a unified docker-compose.yml file configuring the execution of PostgreSQL, Redis, n8n, and Evolution API side-by-side on the same user-defined bridge network5.  
This file accurately reproduces the environmental configurations, strict health checks, persistent volumes, and explicit community package authorizations required to satisfy the system constraints discussed throughout the analysis6.

YAML  
version: '3.8'  
services:  
  postgres:  
    image: postgres:16-alpine  
    container\_name: postgres\_db  
    restart: unless-stopped  
    environment:  
      POSTGRES\_USER: ${POSTGRES\_USER:-n8n}  
      POSTGRES\_PASSWORD: ${POSTGRES\_PASSWORD:-password}  
      POSTGRES\_DB: ${POSTGRES\_DB:-n8n}  
    volumes:  
      \- postgres\_data:/var/lib/postgresql/data  
    healthcheck:  
      test: \["CMD-SHELL", "pg\_isready \-U ${POSTGRES\_USER:-n8n} \-d ${POSTGRES\_DB:-n8n}"\]  
      interval: 10s  
      timeout: 5s  
      retries: 5  
    networks:  
      \- app\_network

  redis:  
    image: redis:7-alpine  
    container\_name: redis\_cache  
    restart: unless-stopped  
    command: redis-server \--appendonly yes  
    volumes:  
      \- redis\_data:/data  
    networks:  
      \- app\_network

  n8n:  
    image: n8nio/n8n:latest  
    container\_name: n8n\_app  
    restart: unless-stopped  
    ports:  
      \- "127.0.0.1:5678:5678"  
    environment:  
      \- NODE\_ENV=production  
      \- DB\_TYPE=postgresdb  
      \- DB\_POSTGRESDB\_HOST=postgres  
      \- DB\_POSTGRESDB\_PORT=5432  
      \- DB\_POSTGRESDB\_USER=${POSTGRES\_USER:-n8n}  
      \- DB\_POSTGRESDB\_PASSWORD=${POSTGRES\_PASSWORD:-password}  
      \- DB\_POSTGRESDB\_DATABASE=${POSTGRES\_DB:-n8n}  
      \- N8N\_ENCRYPTION\_KEY=${N8N\_ENCRYPTION\_KEY:-replace\_with\_a\_highly\_secure\_randomized\_key}  
      \- N8N\_COMMUNITY\_PACKAGES\_ENABLED=true  
      \- N8N\_UNVERIFIED\_PACKAGES\_ENABLED=true  
      \- WEBHOOK\_URL=http://localhost:5678/  
      \- GENERIC\_TIMEZONE=Africa/Lagos  
    depends\_on:  
      postgres:  
        condition: service\_healthy  
      redis:  
        condition: service\_started  
    volumes:  
      \- n8n\_data:/home/node/.n8n  
    networks:  
      \- app\_network

  evolution\_api:  
    image: evoapicloud/evolution-api:v2.3.7  
    container\_name: evolution\_api  
    restart: unless-stopped  
    ports:  
      \- "127.0.0.1:8080:8080"  
    environment:  
      \- SERVER\_URL=http://localhost:8080  
      \- AUTHENTICATION\_API\_KEY=${EVOLUTION\_API\_KEY:-admin\_secret\_key}  
      \- DATABASE\_PROVIDER=postgresql  
      \- DATABASE\_CONNECTION\_URI=postgresql://${POSTGRES\_USER:-n8n}:${POSTGRES\_PASSWORD:-password}@postgres:5432/${POSTGRES\_DB:-n8n}?schema=public  
      \- CACHE\_REDIS\_ENABLED=true  
      \- CACHE\_REDIS\_URI=redis://redis:6379  
      \- CONFIG\_SESSION\_PHONE\_CLIENT=n8n\_Integration  
      \- LOG\_LEVEL=ERROR,WARN,WEBHOOKS  
    depends\_on:  
      postgres:  
        condition: service\_healthy  
      redis:  
        condition: service\_started  
    volumes:  
      \- evolution\_instances:/evolution/instances  
    networks:  
      \- app\_network

volumes:  
  postgres\_data:  
  redis\_data:  
  n8n\_data:  
  evolution\_instances:

networks:  
  app\_network:  
    driver: bridge

## **10\. Recommended Learning Order**

Attempting to build and orchestrate five independent technological domains concurrently often leads to unresolvable routing conflicts. Adopting a structured execution sequence mitigates configuration friction, isolating variables and enabling progressive component verification.

1. **Deploy the Infrastructure Backbone**: Execute the docker-compose.yml to spin up PostgreSQL and Redis. Verify via Docker Desktop that these background processes indicate a "Healthy" status. Wait a full minute for PostgreSQL to complete initial user and database provisioning tasks prior to launching dependent applications.  
2. **Launch n8n and Import Node Libraries**: Bring up the n8n application container. Configure the initial owner credentials upon navigating to the local web interface (localhost:5678). Immediately access the Community Nodes panel and import any required repositories, ensuring N8N\_COMMUNITY\_PACKAGES\_ENABLED=true functions correctly.  
3. **Initialize the Evolution API Middle-layer**: Activate the Evolution API container and navigate to its management endpoint. Execute an HTTP POST to generate the Baileys instance session, scan the resulting QR code with a dedicated WhatsApp mobile device, and configure the webhook routes targeting the n8n application. At this stage, you possess a functional input pipeline transmitting live WhatsApp messages into the n8n canvas.  
4. **Construct the Redis Debounce Engine**: Focus exclusively on creating the buffering logic inside n8n. Do not append AI processing yet. Develop the workflow to extract the phone number, set the last\_ts Redis keys, initiate the Wait node, and perform the timestamp comparison validation. Ensure that multiple rapid text inputs from WhatsApp accurately consolidate into a single data payload post-timer expiration.  
5. **Connect and Tune Claude AI**: Feed the unified, debounced text string to the Anthropic HTTP Request node. Draft the rigorous system prompt governing conversational behavior, implement cache\_control: ephemeral headers to minimize token costs, and test iterative conversation chains verifying the prompt accurately tracks context history and enforces the JSON output schema.  
6. **Implement External API Functions (Cal.com & Airtable)**: Introduce the external REST operations only after the LLM accurately detects lead qualification intent. Connect the Airtable node utilizing the Personal Access Token to generate CRM log records based on the AI's output. Subsequently, configure the Cal.com v2 HTTP queries to fetch availability and negotiate scheduling slots conversationally, concluding with an outbound POST action cementing the appointment.  
7. **Deploy the Reporting Automation**: Construct the final automated cron-job to dispatch daily reporting metrics. Design a distinct n8n workflow operating on a Schedule Trigger that queries Airtable for new records and transmits the markdown summary to the host WhatsApp number via the Evolution API.

## **11\. Manual Authentication & UI Configuration Steps**

Before constructing the automation logic, several platform-specific authentication tokens and API keys must be manually generated and configured within the n8n interface. These steps cannot be automated because they require administrative privileges across external dashboards.

### **Anthropic (Claude) API Configuration**

When configuring the HTTP Request node in n8n to call the Claude API natively, you cannot use standard Bearer token authentication29.

1. Navigate to the Anthropic Console (console.anthropic.com), open **Settings \> API Keys**, and click **Create Key**29.  
2. In your n8n HTTP Request node, set the Authentication method to "Header Auth"31.  
3. Manually add the key with the header name x-api-key31. Ensure no trailing white spaces are copied over from the console, as this will trigger an immediate "invalid x-api-key" error32.  
4. Additionally, you must explicitly declare an anthropic-version header set specifically to 2023-06-0129.

### **Airtable Personal Access Token (PAT)**

To allow n8n to seamlessly upsert data without hitting legacy API deprecation walls, you must configure a PAT.

1. Log into Airtable and navigate to airtable.com/create/tokens60.  
2. Click **Create new Token** and grant it three specific scopes: data.records:read, data.records:write, and schema.bases:read60.  
3. Apply the token to your specific Lead CRM base. Copy the generated string into your n8n Airtable node credentials35.

### **Evolution API Session and WhatsApp Device Linking**

Once the Docker containers are live, you must physically link a WhatsApp mobile application to the Evolution API instance. It is highly recommended to use a disposable or test number first3.

1. With Evolution API running, use a tool like Postman or cURL to send a POST request to http://localhost:8080/instance/create8.  
2. Include the header apikey: \<your\_global\_admin\_key\>7.  
3. Supply the JSON body: {"instanceName": "my-bot", "qrcode": true, "integration": "WHATSAPP-BAILEYS"}7.  
4. The API will respond with a payload containing a Base64-encoded QR code. Decode or render this image and scan it via the "Linked Devices" menu in your mobile WhatsApp application7.

## **12\. Core n8n Workflow JSON (Redis Debounce Boilerplate)**

Because importing raw execution arrays for full multi-agent integrations can trigger schema mismatches, constructing the Redis Message Debounce layer using core n8n logic ensures maximum stability.  
Below is the foundational JSON structure required to catch the webhook, determine the wait window, interact with Redis, and consolidate fragmented conversational blocks. Save this block as a .json file and import it directly into your n8n canvas using the **Workflows \-\> Import from File** menu option.

JSON  
{  
  "name": "WhatsApp Redis Debounce Logic",  
  "nodes": \[  
    {  
      "parameters": {  
        "httpMethod": "POST",  
        "path": "evolution-inbound",  
        "options": {}  
      },  
      "id": "webhook-trigger",  
      "name": "Webhook",  
      "type": "n8n-nodes-base.webhook",  
      "typeVersion": 1,  
      "position": \[0, 0\]  
    },  
    {  
      "parameters": {  
        "values": {  
          "number": \[  
            {  
              "name": "minWords",  
              "value": 3  
            },  
            {  
              "name": "waitLong",  
              "value": 10  
            },  
            {  
              "name": "waitShort",  
              "value": 20  
            }  
          \]  
        },  
        "options": {}  
      },  
      "id": "config-node",  
      "name": "Config Parameters",  
      "type": "n8n-nodes-base.set",  
      "typeVersion": 2,  
      "position": \[200, 0\]  
    },  
    {  
      "parameters": {  
        "jsCode": "const msg \= $json.body?.data?.message?.conversation || '';\\nconst wordCount \= msg.split(/\\\\s+/).filter(w \=\> w).length;\\nconst { minWords, waitLong, waitShort } \= $items('Config Parameters')\[0\].json;\\nconst waitSeconds \= wordCount \< minWords ? waitShort : waitLong;\\nreturn \[{ json: { context\_id: $json.body?.sender, message: msg, waitSeconds, current\_ts: Date.now() } }\];"  
      },  
      "id": "calc-wait-time",  
      "name": "Determine Wait Time",  
      "type": "n8n-nodes-base.code",  
      "typeVersion": 2,  
      "position": \[400, 0\]  
    },  
    {  
      "parameters": {  
        "amount": "={{ $json.waitSeconds }}",  
        "unit": "seconds"  
      },  
      "id": "wait-node",  
      "name": "Wait For Inactivity",  
      "type": "n8n-nodes-base.wait",  
      "typeVersion": 1,  
      "position": \[600, 0\]  
    },  
    {  
      "parameters": {  
        "jsCode": "/\* Consolidation logic after Redis state extraction \*/\\nconst j \= items\[0\].json;\\nconst raw \= Array.isArray(j.buffer) ? j.buffer : \[\];\\nconst buffer \= raw.map(x \=\> {\\n  try { return typeof x \=== 'string' ? JSON.parse(x) : x; } \\n  catch { return null; }\\n}).filter(Boolean);\\nbuffer.sort((a, b) \=\> new Date(a.timestamp) \- new Date(b.timestamp));\\nconst texts \= buffer.map(e \=\> e.text).join('\\\\n');\\nreturn \[{ json: { combined\_message: texts, sender: j.context\_id } }\];"  
      },  
      "id": "consolidate-buffer",  
      "name": "Consolidate Buffer",  
      "type": "n8n-nodes-base.code",  
      "typeVersion": 2,  
      "position": \[800, 0\]  
    }  
  \],  
  "connections": {  
    "Webhook": {  
      "main": \[  
        \[  
          {  
            "node": "Config Parameters",  
            "type": "main",  
            "index": 0  
          }  
        \]  
      \]  
    },  
    "Config Parameters": {  
      "main": \[  
        \[  
          {  
            "node": "Determine Wait Time",  
            "type": "main",  
            "index": 0  
          }  
        \]  
      \]  
    },  
    "Determine Wait Time": {  
      "main": \[  
        \[  
          {  
            "node": "Wait For Inactivity",  
            "type": "main",  
            "index": 0  
          }  
        \]  
      \]  
    },  
    "Wait For Inactivity": {  
      "main": \[  
        \[  
          {  
            "node": "Consolidate Buffer",  
            "type": "main",  
            "index": 0  
          }  
        \]  
      \]  
    }  
  }  
}

Note: In the full implementation, you will sandwich your n8n Redis core nodes between the "Determine Wait Time" and "Wait for Inactivity" nodes. The Redis nodes must push the context\_id and payload into your containerized memory, and a final IF node will compare your current\_ts against the latest Redis state before passing the data to the "Consolidate Buffer" block50.

#### **Works cited**

1. Evolution API WhatsApp: Open Source Alternative to Integrate \- GuruSup, [https://gurusup.com/blog/evolution-api-whatsapp](https://gurusup.com/blog/evolution-api-whatsapp)  
2. Evolution API is an open-source WhatsApp integration API \- GitHub, [https://github.com/evolution-foundation/evolution-api](https://github.com/evolution-foundation/evolution-api)  
3. WhatsApp API with n8n: 2026 Guide & Ban Risks | AIBuildr Blog, [https://aibuildr.tech/blog/how-to-use-whatsapp-business-api-free-n8n-guide/](https://aibuildr.tech/blog/how-to-use-whatsapp-business-api-free-n8n-guide/)  
4. Evolution API \- Grokipedia, [https://grokipedia.com/page/Evolution\_API](https://grokipedia.com/page/Evolution_API)  
5. Production-Ready n8n with Workers using Docker Compose \- GitHub, [https://github.com/davorpavlov/n8n-workers-docker](https://github.com/davorpavlov/n8n-workers-docker)  
6. Evolution API Redis Disconnect & Iptables Errors on YunoHost/Docker Setup \- Questions, [https://community.n8n.io/t/evolution-api-redis-disconnect-iptables-errors-on-yunohost-docker-setup/294615](https://community.n8n.io/t/evolution-api-redis-disconnect-iptables-errors-on-yunohost-docker-setup/294615)  
7. evolution-api-v2 | Skills Marketplace \- LobeHub, [https://lobehub.com/skills/openclaw-skills-evolution-api](https://lobehub.com/skills/openclaw-skills-evolution-api)  
8. evolution-api | Skills Marketplace \- LobeHub, [https://lobehub.com/skills/neversight-learn-skills.dev-evolution-api](https://lobehub.com/skills/neversight-learn-skills.dev-evolution-api)  
9. Webhooks \- Evolution API, [https://evolutionapi-evolution-api-90.mintlify.app/events/webhooks](https://evolutionapi-evolution-api-90.mintlify.app/events/webhooks)  
10. n8n node stuck in "Loading Data" despite API returning successful response \#2533 \- GitHub, [https://github.com/evolution-foundation/evolution-api/issues/2533](https://github.com/evolution-foundation/evolution-api/issues/2533)  
11. n8n Docker Install: A 5-Minute Guide with Docker Desktop (2025) \- Axe Automation, [https://www.axeautomation.co/blog/n8n-docker-install-guide-with-docker-desktop-2025](https://www.axeautomation.co/blog/n8n-docker-install-guide-with-docker-desktop-2025)  
12. Full Steps to Use n8n Platform with Docker Desktop for Free \- Medium, [https://medium.com/@fhattat/full-steps-to-use-n8n-platform-with-docker-desktop-for-free-ff02f20110fd](https://medium.com/@fhattat/full-steps-to-use-n8n-platform-with-docker-desktop-for-free-ff02f20110fd)  
13. Deploying n8n with Docker: From Local Setups to a Radically Simple Cloud Alternative, [https://sealos.io/blog/how-to-deploy-n8n-workflow-automation-on-sealos/](https://sealos.io/blog/how-to-deploy-n8n-workflow-automation-on-sealos/)  
14. Use Docker Compose | Deploy \- n8n Docs, [https://docs.n8n.io/deploy/host-n8n/install-options/use-a-cloud-provider/use-docker-compose](https://docs.n8n.io/deploy/host-n8n/install-options/use-a-cloud-provider/use-docker-compose)  
15. Nodes | Deploy \- n8n Docs, [https://docs.n8n.io/deploy/host-n8n/configure-n8n/basic-configuration/use-environment-variables/nodes](https://docs.n8n.io/deploy/host-n8n/configure-n8n/basic-configuration/use-environment-variables/nodes)  
16. Environment variable installation | Nodes \- n8n Docs, [https://docs.n8n.io/integrations/community-nodes/installation-and-management/environment-variable-installation](https://docs.n8n.io/integrations/community-nodes/installation-and-management/environment-variable-installation)  
17. dhi9/n8n-nodes-evolution-api-en \- GitHub, [https://github.com/dhi9/n8n-nodes-evolution-api-en](https://github.com/dhi9/n8n-nodes-evolution-api-en)  
18. ilyasskarroumi/n8n-nodes-evolution-api-eng \- GitHub, [https://github.com/ilyasskarroumi/evolution-api-n8n-nodes](https://github.com/ilyasskarroumi/evolution-api-n8n-nodes)  
19. Self-Host n8n on a VPS with Docker and PostgreSQL | Blog \- RDP.sh, [https://rdp.sh/en/blog/self-host-n8n-on-a-vps-with-docker-and-postgresql](https://rdp.sh/en/blog/self-host-n8n-on-a-vps-with-docker-and-postgresql)  
20. GitHub \- oriondesign2015/n8n-nodes-evolution-api, [https://github.com/oriondesign2015/n8n-nodes-evolution-api](https://github.com/oriondesign2015/n8n-nodes-evolution-api)  
21. Freelancer \- n8n DevOps – Migrate One-Click Hostinger to Queue Mode (Docker \+ Redis \+ PostgreSQL), [https://community.n8n.io/t/freelancer-n8n-devops-migrate-one-click-hostinger-to-queue-mode-docker-redis-postgresql/291808](https://community.n8n.io/t/freelancer-n8n-devops-migrate-one-click-hostinger-to-queue-mode-docker-redis-postgresql/291808)  
22. Install n8n on Windows with Docker (Step-by-Step) \- DEV Community, [https://dev.to/swapnil-ahmmed-shishir/install-n8n-on-windows-with-docker-step-by-step-3dc3](https://dev.to/swapnil-ahmmed-shishir/install-n8n-on-windows-with-docker-step-by-step-3dc3)  
23. n8n Kubernetes Deployment with PostgreSQL and Redis | by Appala Sivakumar Sabbi, [https://medium.com/@sivasabbi/n8n-kubernetes-deployment-with-postgresql-and-redis-bf087df283dd](https://medium.com/@sivasabbi/n8n-kubernetes-deployment-with-postgresql-and-redis-bf087df283dd)  
24. How to Self-Host n8n on a High-Availability VPS (Complete Docker Guide) \- MassiveGRID, [https://massivegrid.com/blog/self-host-n8n-docker-guide/](https://massivegrid.com/blog/self-host-n8n-docker-guide/)  
25. Install n8n with Docker Compose on a VPS (PostgreSQL) \- Virtua.Cloud, [https://www.virtua.cloud/learn/en/tutorials/install-n8n-docker-compose-vps](https://www.virtua.cloud/learn/en/tutorials/install-n8n-docker-compose-vps)  
26. How to Build a RAG System with Claude in 2026 \- AY Automate, [https://www.ayautomate.com/blog/how-to-build-rag-with-claude](https://www.ayautomate.com/blog/how-to-build-rag-with-claude)  
27. The N8N \+ Claude Architecture I Use for Every AI Agent I Build (Copy My System) \- Medium, [https://medium.com/write-a-catalyst/the-n8n-claude-architecture-i-use-for-every-ai-agent-i-build-copy-my-system-ef6c09cda2c1](https://medium.com/write-a-catalyst/the-n8n-claude-architecture-i-use-for-every-ai-agent-i-build-copy-my-system-ef6c09cda2c1)  
28. Anthropic Prompt Caching for Tool-Heavy Agents in n8n \- Help me Build my Workflow, [https://community.n8n.io/t/anthropic-prompt-caching-for-tool-heavy-agents-in-n8n/299640](https://community.n8n.io/t/anthropic-prompt-caching-for-tool-heavy-agents-in-n8n/299640)  
29. Anthropic credentials | Nodes \- n8n Docs, [https://docs.n8n.io/integrations/builtin/credentials/anthropic](https://docs.n8n.io/integrations/builtin/credentials/anthropic)  
30. Claude and HTTP Request: Automate Workflows with n8n, [https://n8n.io/integrations/claude/and/http-request/](https://n8n.io/integrations/claude/and/http-request/)  
31. Build a No-Code AI Agent in 30 Minutes Using n8n \+ Claude (Full Walkthrough), [https://dev.to/dextralabs/build-a-no-code-ai-agent-in-30-minutes-using-n8n-claude-full-walkthrough-3cid](https://dev.to/dextralabs/build-a-no-code-ai-agent-in-30-minutes-using-n8n-claude-full-walkthrough-3cid)  
32. Anthropic API authentication error in HTTP Request node — self-hosted n8n on Docker, [https://community.n8n.io/t/anthropic-api-authentication-error-in-http-request-node-self-hosted-n8n-on-docker/283595](https://community.n8n.io/t/anthropic-api-authentication-error-in-http-request-node-self-hosted-n8n-on-docker/283595)  
33. How we score every inbound lead with Claude \- Pattern, [https://www.pattern.co.nz/insight/how-we-score-every-inbound-lead-with-claude/](https://www.pattern.co.nz/insight/how-we-score-every-inbound-lead-with-claude/)  
34. AI sales assistant with GPT & Claude: qualify leads, book meetings | n8n workflow template, [https://n8n.io/workflows/9026-ai-sales-assistant-with-gpt-and-claude-qualify-leads-book-meetings/](https://n8n.io/workflows/9026-ai-sales-assistant-with-gpt-and-claude-qualify-leads-book-meetings/)  
35. jeremylongshore/lead-followup-system-n8n: Automated B2B lead capture and qualification system with AI scoring, Tally integration, and Airtable CRM \- GitHub, [https://github.com/jeremylongshore/lead-followup-system-n8n](https://github.com/jeremylongshore/lead-followup-system-n8n)  
36. Building an AI News Curation Agent with n8n, Claude, and WordPress REST API, [https://dev.to/hackceleration/building-an-ai-news-curation-agent-with-n8n-claude-and-wordpress-rest-api-1mhh](https://dev.to/hackceleration/building-an-ai-news-curation-agent-with-n8n-claude-and-wordpress-rest-api-1mhh)  
37. Claude Code Token Optimization: $387→$142/mo Case Study | Bartosz Gaca, [https://bartoszgaca.pl/en/news/claude-code-token-optimization-caveman-2026-en/](https://bartoszgaca.pl/en/news/claude-code-token-optimization-caveman-2026-en/)  
38. I extended my Claude usage limits by 50%. Here's what you need to do. \- Keith Manaloto, [https://keithmanaloto.medium.com/i-extended-my-claude-usage-limits-by-50-heres-what-you-need-to-do-50ae4bf4f598](https://keithmanaloto.medium.com/i-extended-my-claude-usage-limits-by-50-heres-what-you-need-to-do-50ae4bf4f598)  
39. restyler/awesome-n8n: Useful n8n resources: list of community nodes and tutorials \- GitHub, [https://github.com/restyler/awesome-n8n](https://github.com/restyler/awesome-n8n)  
40. Actions · oriondesign2015/n8n-nodes-evolution-api \- GitHub, [https://github.com/oriondesign2015/n8n-nodes-evolution-api/actions](https://github.com/oriondesign2015/n8n-nodes-evolution-api/actions)  
41. Autocache \- Intelligent Anthropic API Cache Proxy Automatically inject cache-control fields into Claude API requests to reduce costs by up to 90% and latency by up to 85%. Works as a transparent drop-in replacement for popular AI platforms like n8n, Flowise, Make.com, LangChain, and LlamaIndex—no code changes required · GitHub, [https://github.com/montevive/autocache](https://github.com/montevive/autocache)  
42. Get a booking \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/bookings/get-a-booking](https://cal.com/docs/api-reference/v2/bookings/get-a-booking)  
43. Migrating from API v1 to v2 \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/v1-v2-differences](https://cal.com/docs/api-reference/v2/v1-v2-differences)  
44. Create a booking \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/bookings/create-a-booking](https://cal.com/docs/api-reference/v2/bookings/create-a-booking)  
45. Introduction to API v2 \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/introduction](https://cal.com/docs/api-reference/v2/introduction)  
46. Get available time slots for an event type \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/slots/get-available-time-slots-for-an-event-type](https://cal.com/docs/api-reference/v2/slots/get-available-time-slots-for-an-event-type)  
47. Get User Available Slots | @calcom/api: Public API for Cal.com | Postman API Network, [https://www.postman.com/calcom/cal-com-workspace/request/jvxl7fz/get-user-available-slots](https://www.postman.com/calcom/cal-com-workspace/request/jvxl7fz/get-user-available-slots)  
48. 1000 Premium Templates for n8n \- Download link at Cloudfy, [https://www.cloudfy.host/templates](https://www.cloudfy.host/templates)  
49. Handle voice-based appointment bookings with OpenAI, Cal.com and WhatsApp \- N8N, [https://n8n.io/workflows/15117-handle-voice-based-appointment-bookings-with-openai-calcom-and-whatsapp/](https://n8n.io/workflows/15117-handle-voice-based-appointment-bookings-with-openai-calcom-and-whatsapp/)  
50. Message buffer system with Redis for efficient processing | n8n workflow template, [https://n8n.io/workflows/3832-message-buffer-system-with-redis-for-efficient-processing/](https://n8n.io/workflows/3832-message-buffer-system-with-redis-for-efficient-processing/)  
51. Debounce for chat agents in n8n message grouping better memory lower cost : r/AI\_Agents, [https://www.reddit.com/r/AI\_Agents/comments/1n5t9xp/debounce\_for\_chat\_agents\_in\_n8n\_message\_grouping/](https://www.reddit.com/r/AI_Agents/comments/1n5t9xp/debounce_for_chat_agents_in_n8n_message_grouping/)  
52. WhatsApp Triggers in Make Scenarios: 2026 Guide \- Whatsable, [https://whatsable.app/blog/whatsapp-triggers-in-make-scenarios-2026-guide](https://whatsable.app/blog/whatsapp-triggers-in-make-scenarios-2026-guide)  
53. Implementing a Scalable Message Buffer for Natural AI Conversations in n8n, [https://dev.to/einarcesar/implementing-a-scalable-message-buffer-for-natural-ai-conversations-in-n8n-poj](https://dev.to/einarcesar/implementing-a-scalable-message-buffer-for-natural-ai-conversations-in-n8n-poj)  
54. Anyone help me for ready buffer system with facebook messenger Chat bot, [https://community.n8n.io/t/anyone-help-me-for-ready-buffer-system-with-facebook-messenger-chat-bot/297585](https://community.n8n.io/t/anyone-help-me-for-ready-buffer-system-with-facebook-messenger-chat-bot/297585)  
55. WhatsApp Debounce Flow: Combine Multiple Rapid Messages into One AI Response Using Redis ( n8n) \- Tips & Tricks, [https://community.n8n.io/t/whatsapp-debounce-flow-combine-multiple-rapid-messages-into-one-ai-response-using-redis-n8n/225494](https://community.n8n.io/t/whatsapp-debounce-flow-combine-multiple-rapid-messages-into-one-ai-response-using-redis-n8n/225494)  
56. How to Use the Debounce Pattern in n8n to Send One Natural Reply Instead of Spammy Responses \- GrowwStacks, [https://growwstacks.com/blog/n8n-debounce-pattern-for-natural-ai-replies](https://growwstacks.com/blog/n8n-debounce-pattern-for-natural-ai-replies)  
57. Confirm a booking \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/bookings/confirm-a-booking](https://cal.com/docs/api-reference/v2/bookings/confirm-a-booking)  
58. Get all bookings for an organization user \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/orgs-users-bookings/get-all-bookings-for-an-organization-user](https://cal.com/docs/api-reference/v2/orgs-users-bookings/get-all-bookings-for-an-organization-user)  
59. Production-ready lead capture and CRM automation using n8n, Google Sheets, and Airtable. \- GitHub, [https://github.com/YogiHarshil/n8n-lead-automation](https://github.com/YogiHarshil/n8n-lead-automation)  
60. Send a daily email summary of new Airtable contacts via Gmail | n8n workflow template, [https://n8n.io/workflows/13456-send-a-daily-email-summary-of-new-airtable-contacts-via-gmail/](https://n8n.io/workflows/13456-send-a-daily-email-summary-of-new-airtable-contacts-via-gmail/)  
61. Capture, qualify, and route real estate leads with WhatsApp, Typeform, Airtable, Slack, Gmail, and GPT-4.1-mini | n8n workflow template, [https://n8n.io/workflows/12820-capture-qualify-and-route-real-estate-leads-with-whatsapp-typeform-airtable-slack-gmail-and-gpt-41-mini/](https://n8n.io/workflows/12820-capture-qualify-and-route-real-estate-leads-with-whatsapp-typeform-airtable-slack-gmail-and-gpt-41-mini/)  
62. Reserve a slot \- Cal.com Docs, [https://cal.com/docs/api-reference/v2/slots/reserve-a-slot](https://cal.com/docs/api-reference/v2/slots/reserve-a-slot)  
63. Track WhatsApp group message activity with Airtable database | n8n workflow template, [https://n8n.io/workflows/5684-track-whatsapp-group-message-activity-with-airtable-database/](https://n8n.io/workflows/5684-track-whatsapp-group-message-activity-with-airtable-database/)  
64. evolution-api/docker-compose.yaml at main \- GitHub, [https://github.com/evolution-foundation/evolution-api/blob/main/docker-compose.yaml](https://github.com/evolution-foundation/evolution-api/blob/main/docker-compose.yaml)  
65. \[BUG\] Persistent 'redis disconnected' Error in Docker Compose (HostGator VPS) \- n8n Integration Fails · Issue \#2114 · evolution-foundation/evolution-api \- GitHub, [https://github.com/evolution-foundation/evolution-api/issues/2114](https://github.com/evolution-foundation/evolution-api/issues/2114)