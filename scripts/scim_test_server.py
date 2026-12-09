#!/usr/bin/env python3
"""Minimal SCIM 2.0 test endpoint for the IAM engineering lab (Topic 6).

Standard library only. Stores users and groups in memory, checks a bearer token,
and logs every request (method, path, body) to ~/scim-lab/requests.log so the
requests Okta and Entra send can be read afterwards. Not for production use.

Token: read from the file named by SCIM_TOKEN_FILE (default ~/.scim_token).
Port:  SCIM_PORT (default 8080), bound to 127.0.0.1 only.
"""
import json
import os
import re
import sys
import uuid
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

BASE = "/scim/v2"
PORT = int(os.environ.get("SCIM_PORT", "8080"))
TOKEN_FILE = os.path.expanduser(os.environ.get("SCIM_TOKEN_FILE", "~/.scim_token"))
LOG_DIR = os.path.expanduser("~/scim-lab")
LOG_FILE = os.path.join(LOG_DIR, "requests.log")

USERS = {}
GROUPS = {}


def now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def load_token():
    with open(TOKEN_FILE) as f:
        return f.read().strip()


def log(line):
    os.makedirs(LOG_DIR, exist_ok=True)
    with open(LOG_FILE, "a") as f:
        f.write(line + "\n")
    print(line, flush=True)


def meta(kind, obj_id):
    return {"resourceType": kind, "created": now(), "lastModified": now(),
            "location": f"{BASE}/{kind}s/{obj_id}"}


def to_bool(v):
    if isinstance(v, str) and v.lower() in ("true", "false"):
        return v.lower() == "true"
    return v


def set_path(obj, path, value):
    """Apply a SCIM patch path to obj. Handles dotted paths and simple filters."""
    m = re.match(r'^(\w+)\[.*\]\.(\w+)$', path)  # emails[type eq "work"].value
    if m:
        attr, sub = m.groups()
        items = obj.setdefault(attr, [{}])
        if not items:
            items.append({})
        items[0][sub] = value
        return
    parts = path.split(".")
    cur = obj
    for p in parts[:-1]:
        cur = cur.setdefault(p, {})
    cur[parts[-1]] = to_bool(value) if parts[-1] == "active" else value


def patch_user(user, ops):
    for op in ops:
        kind = op.get("op", "").lower()
        path = op.get("path")
        value = op.get("value")
        if kind in ("add", "replace"):
            if path:
                set_path(user, path, value)
            elif isinstance(value, dict):
                for k, v in value.items():
                    set_path(user, k, v)
        elif kind == "remove" and path:
            user.pop(path, None)
    user["meta"]["lastModified"] = now()


def patch_group(group, ops):
    members = group.setdefault("members", [])
    for op in ops:
        kind = op.get("op", "").lower()
        path = op.get("path") or ""
        value = op.get("value")
        if path == "members" or path == "":
            if kind == "add":
                for m in (value if isinstance(value, list) else []):
                    if not any(x.get("value") == m.get("value") for x in members):
                        members.append(m)
            elif kind == "replace":
                if path == "members":
                    group["members"] = members = list(value or [])
                elif isinstance(value, dict) and "displayName" in value:
                    group["displayName"] = value["displayName"]
            elif kind == "remove" and path == "members":
                if value:
                    ids = {m.get("value") for m in value}
                    group["members"] = members = [x for x in members if x.get("value") not in ids]
                else:
                    group["members"] = members = []
        elif path.startswith("members[") and kind == "remove":
            m = re.search(r'"([^"]+)"', path)
            if m:
                group["members"] = members = [x for x in members if x.get("value") != m.group(1)]
        elif path == "displayName":
            group["displayName"] = value
    group["meta"]["lastModified"] = now()


def list_response(items):
    return {"schemas": ["urn:ietf:params:scim:api:messages:2.0:ListResponse"],
            "totalResults": len(items), "startIndex": 1, "itemsPerPage": len(items),
            "Resources": items}


def error(status, detail):
    return status, {"schemas": ["urn:ietf:params:scim:api:messages:2.0:Error"],
                    "status": str(status), "detail": detail}


def apply_filter(store, flt):
    if not flt:
        return list(store.values())
    m = re.match(r'^\s*(\w+(?:\.\w+)?)\s+eq\s+"?([^"]*)"?\s*$', flt, re.I)
    if not m:
        return list(store.values())
    attr, val = m.groups()
    out = []
    for obj in store.values():
        cur = obj
        for p in attr.split("."):
            cur = cur.get(p) if isinstance(cur, dict) else None
        if isinstance(cur, str) and cur.lower() == val.lower():
            out.append(obj)
    return out


class Handler(BaseHTTPRequestHandler):
    server_version = "scim-test/1.0"

    def log_message(self, *a):
        pass

    def send_json(self, status, body=None):
        data = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/scim+json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if data:
            self.wfile.write(data)

    def handle_any(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length).decode() if length else ""
        auth_ok = self.headers.get("Authorization", "") == f"Bearer {load_token()}"
        log(f"--- {now()} {self.command} {self.path} auth={'ok' if auth_ok else 'FAILED'}")
        if raw:
            log(raw)
        if not auth_ok:
            return self.send_json(401, error(401, "Unauthorized")[1])
        try:
            body = json.loads(raw) if raw else {}
        except ValueError:
            return self.send_json(400, error(400, "Invalid JSON")[1])
        status, resp = self.route(body)
        log(f"=> {status}")
        self.send_json(status, resp)

    def route(self, body):
        url = urlparse(self.path)
        path = url.path
        if path.startswith(BASE):
            path = path[len(BASE):]
        path = path.rstrip("/")
        qs = parse_qs(url.query)
        parts = [p for p in path.split("/") if p]
        method = self.command

        if parts == ["ServiceProviderConfig"]:
            return 200, {"schemas": ["urn:ietf:params:scim:schemas:core:2.0:ServiceProviderConfig"],
                         "patch": {"supported": True}, "bulk": {"supported": False},
                         "filter": {"supported": True, "maxResults": 100},
                         "changePassword": {"supported": False}, "sort": {"supported": False},
                         "etag": {"supported": False},
                         "authenticationSchemes": [{"type": "oauthbearertoken", "name": "Bearer token"}]}
        if parts in (["Schemas"], ["ResourceTypes"]):
            return 200, list_response([])
        if not parts or parts[0] not in ("Users", "Groups"):
            return error(404, "Not found")

        store, kind = (USERS, "User") if parts[0] == "Users" else (GROUPS, "Group")
        schema = f"urn:ietf:params:scim:schemas:core:2.0:{kind}"

        if len(parts) == 1:
            if method == "GET":
                return 200, list_response(apply_filter(store, (qs.get("filter") or [""])[0]))
            if method == "POST":
                key = "userName" if kind == "User" else "displayName"
                if any(o.get(key, "").lower() == str(body.get(key, "")).lower() for o in store.values()):
                    return error(409, f"{key} already exists")
                oid = str(uuid.uuid4())
                obj = dict(body)
                obj["schemas"] = [schema]
                obj["id"] = oid
                if "active" in obj:
                    obj["active"] = to_bool(obj["active"])
                elif kind == "User":
                    obj["active"] = True
                obj["meta"] = meta(kind, oid)
                store[oid] = obj
                return 201, obj
            return error(405, "Method not allowed")

        oid = parts[1]
        obj = store.get(oid)
        if obj is None:
            return error(404, f"{kind} not found")
        if method == "GET":
            return 200, obj
        if method == "PUT":
            new = dict(body)
            new["schemas"], new["id"], new["meta"] = [schema], oid, obj["meta"]
            new["meta"]["lastModified"] = now()
            store[oid] = new
            return 200, new
        if method == "PATCH":
            ops = body.get("Operations", [])
            (patch_user if kind == "User" else patch_group)(obj, ops)
            return 200, obj
        if method == "DELETE":
            del store[oid]
            return 204, None
        return error(405, "Method not allowed")

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = handle_any


if __name__ == "__main__":
    try:
        load_token()
    except OSError:
        sys.exit(f"Token file not found: {TOKEN_FILE}")
    log(f"=== SCIM test endpoint starting on 127.0.0.1:{PORT}{BASE} ===")
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
