#!/usr/bin/env python3
"""Run App Store Connect API calls from a JSON list (used by the asc workflow).

Input (env ASC_OPS): JSON list of {"method": "GET", "path": "/v1/...", "body": {...}}.
Secrets come from env ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY. Tokens and keys are never printed.
"""
import json, os, sys, time, urllib.request, urllib.error
import jwt

BASE = "https://api.appstoreconnect.apple.com"

def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
        os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})

def call(method, path, body=None):
    url = path if path.startswith("http") else BASE + path
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            text = r.read().decode()
            return r.status, json.loads(text) if text else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        return e.code, json.loads(text) if text else {}

def main():
    ops = json.loads(os.environ.get("ASC_OPS") or "[]")
    results = []
    for op in ops:
        status, data = call(op.get("method", "GET"), op["path"], op.get("body"))
        results.append({"method": op.get("method", "GET"), "path": op["path"], "status": status, "response": data})
        print(f"{op.get('method','GET')} {op['path']} -> {status}")
    with open("asc-results.json", "w") as f:
        json.dump(results, f, ensure_ascii=False, indent=1)
    if any(r["status"] >= 400 for r in results):
        sys.exit(1)

if __name__ == "__main__":
    main()
