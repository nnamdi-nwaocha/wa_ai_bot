#!/usr/bin/env python3
"""Create n8n credentials and assign them to imported workflows via REST API."""
from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.request

N8N_URL = os.environ.get("N8N_URL", "http://127.0.0.1:5678")
EMAIL = os.environ.get("N8N_OWNER_EMAIL", "admin@localhost.local")
PASSWORD = os.environ.get("N8N_OWNER_PASSWORD", "ChangeMe123!")


def request(method: str, path: str, data: dict | None = None, cookie: str | None = None):
    body = None if data is None else json.dumps(data).encode()
    headers = {"Content-Type": "application/json"}
    if cookie:
        headers["Cookie"] = cookie
    req = urllib.request.Request(f"{N8N_URL}{path}", data=body, headers=headers, method=method)
    with urllib.request.urlopen(req) as resp:
        raw = resp.read().decode()
        cookie_out = resp.headers.get("Set-Cookie")
        parsed = json.loads(raw) if raw else {}
        if isinstance(parsed, dict) and "data" in parsed:
            parsed = parsed["data"]
        return parsed, cookie_out


def main() -> int:
    try:
        _, cookie = request(
            "POST",
            "/rest/login",
            {"emailOrLdapLoginId": EMAIL, "password": PASSWORD},
        )
    except urllib.error.HTTPError as exc:
        print(f"Login failed ({exc.code}). Complete n8n owner setup at {N8N_URL} first.")
        print(f"Use email={EMAIL} password={PASSWORD} from docker-compose env.")
        return 1

    if not cookie:
        print("Login succeeded but no session cookie returned.")
        return 1

    cred_defs = [
        ("Redis Local", "redis", {"host": "redis", "port": 6379, "database": 0}),
        (
            "Anthropic API",
            "httpHeaderAuth",
            {"name": "x-api-key", "value": os.environ.get("ANTHROPIC_API_KEY", "replace-me")},
        ),
        (
            "Airtable PAT",
            "httpHeaderAuth",
            {
                "name": "Authorization",
                "value": f"Bearer {os.environ.get('AIRTABLE_PAT', 'replace-me')}",
            },
        ),
        (
            "Cal.com API",
            "httpHeaderAuth",
            {
                "name": "Authorization",
                "value": f"Bearer {os.environ.get('CAL_API_KEY', 'replace-me')}",
            },
        ),
    ]

    cred_ids: dict[str, str] = {}
    for name, ctype, cdata in cred_defs:
        try:
            result, _ = request(
                "POST",
                "/rest/credentials",
                {"name": name, "type": ctype, "data": cdata},
                cookie,
            )
            cred_ids[name] = result["id"]
            print(f"Created credential: {name} ({result['id']})")
        except urllib.error.HTTPError as exc:
            body = exc.read().decode(errors="replace")
            if "already exists" in body.lower() or exc.code == 409:
                print(f"Credential may already exist: {name}")
            else:
                print(f"Failed to create {name}: {exc.code} {body}")

    workflow_ids = [
        "a1000001-0001-4001-8001-000000000001",
        "a2000002-0002-4002-8002-000000000002",
        "a3000003-0003-4003-8003-000000000003",
    ]

    for wf_id in workflow_ids:
        try:
            wf, _ = request("GET", f"/rest/workflows/{wf_id}", cookie=cookie)
            if isinstance(wf, dict) and "data" in wf:
                wf = wf["data"]
        except urllib.error.HTTPError:
            print(f"Workflow {wf_id} not found — import workflows first.")
            continue

        updated = False
        for node in wf.get("nodes", []):
            creds = node.get("credentials") or {}
            if "redis" in creds and "Redis Local" in cred_ids:
                creds["redis"] = {"id": cred_ids["Redis Local"], "name": "Redis Local"}
                node["credentials"] = creds
                updated = True
            node_name = node.get("name", "")
            node_type = node.get("type", "")
            if node_type == "n8n-nodes-base.httpRequest":
                if "Claude" in node_name and "Anthropic API" in cred_ids:
                    node["credentials"] = {
                        "httpHeaderAuth": {"id": cred_ids["Anthropic API"], "name": "Anthropic API"}
                    }
                    updated = True
                elif "Airtable" in node_name and "Airtable PAT" in cred_ids:
                    node["credentials"] = {
                        "httpHeaderAuth": {"id": cred_ids["Airtable PAT"], "name": "Airtable PAT"}
                    }
                    updated = True
                elif "Cal.com" in node_name and "Cal.com API" in cred_ids:
                    node["credentials"] = {
                        "httpHeaderAuth": {"id": cred_ids["Cal.com API"], "name": "Cal.com API"}
                    }
                    updated = True

        if updated:
            payload = {
                "name": wf["name"],
                "nodes": wf["nodes"],
                "connections": wf["connections"],
                "settings": wf.get("settings", {}),
                "staticData": wf.get("staticData"),
            }
            request("PATCH", f"/rest/workflows/{wf_id}", payload, cookie)
            print(f"Updated credentials on workflow: {wf['name']}")

        request("PATCH", f"/rest/workflows/{wf_id}", {"active": True}, cookie)
        try:
            request("POST", f"/rest/workflows/{wf_id}/publish", {}, cookie)
            print(f"Published workflow: {wf['name']}")
        except urllib.error.HTTPError as exc:
            print(f"Publish via API failed for {wf['name']} ({exc.code}) — run: docker exec n8n_app n8n publish:workflow --id={wf_id}")
        print(f"Activated workflow: {wf['name']}")

    print("Done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
