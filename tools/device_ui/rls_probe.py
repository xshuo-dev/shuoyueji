#!/usr/bin/env python3
"""Check the cover album's RLS/storage isolation with real signed JWTs.

Local-only tool: mints an HS256 token with the local Supabase JWT secret for a
chosen user id, then hit the local Kong endpoint exactly like the app does.
Secrets come from the environment and are never printed or written to disk.

  $env:SUPABASE_ANON_KEY = docker exec supabase_kong_between_us printenv SUPABASE_ANON_KEY
  $env:SUPABASE_JWT_SECRET = docker exec supabase_auth_between_us printenv GOTRUE_JWT_SECRET
  python tools/device_ui/rls_probe.py --space <uuid> --member <uuid> --outsider <uuid> \
      --photo-id <uuid> --storage-path <bucket path>
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid

BASE = "http://127.0.0.1:54321"


def _b64(raw: bytes) -> bytes:
    return base64.urlsafe_b64encode(raw).rstrip(b"=")


def mint_token(secret: str, sub: str, ttl: int = 3600) -> str:
    header = {"alg": "HS256", "typ": "JWT"}
    now = int(time.time())
    payload = {
        "aud": "authenticated",
        "exp": now + ttl,
        "iat": now,
        "sub": sub,
        "role": "authenticated",
        "email": f"{sub[:8]}@rls-probe.local",
    }
    signing = b".".join(
        [
            _b64(json.dumps(header, separators=(",", ":")).encode()),
            _b64(json.dumps(payload, separators=(",", ":")).encode()),
        ]
    )
    signature = _b64(hmac.new(secret.encode(), signing, hashlib.sha256).digest())
    return (signing + b"." + signature).decode()


def request(method: str, path: str, apikey: str, token: str, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, method=method, data=data)
    req.add_header("apikey", apikey)
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=20) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()
    except urllib.error.URLError as error:
        return 0, str(error).encode()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--space", required=True)
    parser.add_argument("--member", required=True)
    parser.add_argument("--outsider", required=True)
    parser.add_argument("--photo-id", default="")
    parser.add_argument("--storage-path", default="")
    args = parser.parse_args()

    apikey = os.environ.get("SUPABASE_ANON_KEY", "")
    secret = os.environ.get("SUPABASE_JWT_SECRET", "")
    if not apikey or not secret:
        print("SUPABASE_ANON_KEY and SUPABASE_JWT_SECRET must be set", file=sys.stderr)
        return 2

    member = mint_token(secret, args.member)
    outsider = mint_token(secret, args.outsider)
    rows = (
        f"/rest/v1/couple_cover_photos?select=id,storage_path"
        f"&couple_space_id=eq.{args.space}&deleted_at=is.null"
    )

    report = {}

    status, body = request("GET", rows, apikey, member)
    report["member_select"] = {"status": status, "count": _count(body)}

    status, body = request("GET", rows, apikey, outsider)
    report["outsider_select"] = {"status": status, "count": _count(body)}

    status, body = request(
        "POST",
        "/rest/v1/rpc/reorder_cover_photos",
        apikey,
        outsider,
        {"p_couple_space_id": args.space, "p_photo_ids": []},
    )
    report["outsider_reorder"] = {"status": status, "body": _short(body)}

    status, body = request(
        "POST",
        "/rest/v1/rpc/add_cover_photo",
        apikey,
        outsider,
        {
            "p_storage_path": f"{args.space}/{args.outsider}/{uuid.uuid4()}.png",
            "p_client_request_id": None,
        },
    )
    report["outsider_add"] = {"status": status, "body": _short(body)}

    if args.storage_path:
        path = f"/storage/v1/object/couple-covers/{args.storage_path}"
        status, body = request("GET", path, apikey, member)
        report["member_storage"] = {"status": status, "bytes": len(body)}
        status, body = request("GET", path, apikey, outsider)
        report["outsider_storage"] = {"status": status, "body": _short(body)}

    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


def _count(body: bytes) -> int | str:
    try:
        value = json.loads(body)
        return len(value) if isinstance(value, list) else value
    except Exception:
        return body[:200].decode("utf-8", "replace")


def _short(body: bytes, limit: int = 160) -> str:
    return body[:limit].decode("utf-8", "replace")


if __name__ == "__main__":
    raise SystemExit(main())
