#!/usr/bin/env python3
"""Daily Love QA P0 probe against the isolated local Supabase.

Mints HS256 JWTs for the supplied profile ids (the same local JWT secret the
Flutter app uses through Kong), then exercises the public RPCs and RLS. This
script is deliberately local-only; it never prints the anon key or JWT secret.

Example (PowerShell):
  $env:SUPABASE_ANON_KEY = 'sb_publishable_...'  # local publishable key
  $env:SUPABASE_JWT_SECRET = docker exec supabase_auth_between_us printenv GOTRUE_JWT_SECRET
  python tools/device_ui/daily_qa_p0_probe.py --space <space> --alice <a> --bob <b> --outsider <c>
"""

from __future__ import annotations

import argparse
import base64
import datetime as dt
import hashlib
import hmac
import json
import os
import sys
import time
import urllib.error
import urllib.request

BASE = "http://127.0.0.1:54321"
RESULTS: list[dict] = []


def _b64(raw: bytes) -> bytes:
    return base64.urlsafe_b64encode(raw).rstrip(b"=")


def mint_token(secret: str, sub: str, ttl: int = 3600) -> str:
    now = int(time.time())
    header = _b64(
        json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode()
    )
    payload = _b64(
        json.dumps(
            {
                "aud": "authenticated",
                "exp": now + ttl,
                "iat": now,
                "sub": sub,
                "role": "authenticated",
            },
            separators=(",", ":"),
        ).encode()
    )
    signing = b".".join([header, payload])
    signature = _b64(hmac.new(secret.encode(), signing, hashlib.sha256).digest())
    return (signing + b"." + signature).decode()


def call_rpc(token: str, apikey: str, name: str, body: dict) -> tuple[int, object]:
    request = urllib.request.Request(
        f"{BASE}/rest/v1/rpc/{name}",
        data=json.dumps(body).encode(),
        method="POST",
    )
    request.add_header("apikey", apikey)
    request.add_header("Authorization", f"Bearer {token}")
    request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return response.status, json.loads(response.read() or b"null")
    except urllib.error.HTTPError as error:
        raw = error.read().decode("utf-8", "replace")
        try:
            return error.code, json.loads(raw)
        except json.JSONDecodeError:
            return error.code, raw


def select_rows(token: str, apikey: str, table: str, query: str) -> tuple[int, object]:
    request = urllib.request.Request(f"{BASE}/rest/v1/{table}?{query}")
    request.add_header("apikey", apikey)
    request.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return response.status, json.loads(response.read() or b"null")
    except urllib.error.HTTPError as error:
        raw = error.read().decode("utf-8", "replace")
        try:
            return error.code, json.loads(raw)
        except json.JSONDecodeError:
            return error.code, raw


def record(name: str, ok: bool, detail: str = "") -> None:
    RESULTS.append({"check": name, "ok": ok, "detail": detail})
    print(f"{'PASS' if ok else 'FAIL'}  {name}" + (f"  ({detail})" if detail else ""))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--space", required=True)
    parser.add_argument("--alice", required=True)
    parser.add_argument("--bob", required=True)
    parser.add_argument("--outsider", required=True)
    parser.add_argument("--json", default="")
    args = parser.parse_args()

    apikey = os.environ.get("SUPABASE_ANON_KEY", "")
    secret = os.environ.get("SUPABASE_JWT_SECRET", "")
    if not apikey or not secret:
        print("missing SUPABASE_ANON_KEY / SUPABASE_JWT_SECRET", file=sys.stderr)
        return 2

    alice = mint_token(secret, args.alice)
    bob = mint_token(secret, args.bob)
    outsider = mint_token(secret, args.outsider)
    space = args.space
    today = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=8)).date()
    today_text = today.isoformat()
    RESULTS.clear()

    # Server-authoritative day and member access.
    status, summary = call_rpc(
        alice, apikey, "get_today_together", {"p_couple_space_id": space}
    )
    summary_date = summary.get("date") if isinstance(summary, dict) else None
    record(
        "member: get_today_together is allowed",
        status == 200 and isinstance(summary, dict),
        f"status={status}",
    )
    record(
        "member: summary date is Asia/Shanghai today",
        summary_date == today_text,
        f"date={summary_date} expected={today_text}",
    )

    status, question = call_rpc(
        alice, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    qdate = question.get("question_date") if isinstance(question, dict) else None
    record(
        "member: get_daily_question is allowed",
        status == 200 and isinstance(question, dict) and qdate == today_text,
        f"status={status} question_date={qdate}",
    )

    status, outsider_question = call_rpc(
        outsider, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    record(
        "outsider: cannot read another couple's question",
        status in (401, 403),
        f"status={status} body={outsider_question}",
    )

    # Direct pick must not be exposed. It must not create a question row either.
    before_status, before_rows = select_rows(
        alice,
        apikey,
        "couple_daily_questions",
        f"select=question_date&couple_space_id=eq.{space}&question_date=eq.{today_text}",
    )
    status, picked = call_rpc(
        outsider,
        apikey,
        "pick_daily_question",
        {"p_couple_space_id": space, "p_question_date": today_text},
    )
    after_status, after_rows = select_rows(
        alice,
        apikey,
        "couple_daily_questions",
        f"select=question_date&couple_space_id=eq.{space}&question_date=eq.{today_text}",
    )
    record(
        "outsider: direct pick_daily_question is rejected",
        status != 200,
        f"status={status} body={picked}",
    )
    record(
        "outsider: rejected pick created no question",
        before_rows == after_rows,
        f"before={before_rows} after={after_rows}",
    )

    # Direct deletion must be rejected even with a known space UUID.
    status, deleted = call_rpc(
        outsider,
        apikey,
        "delete_closed_space",
        {"p_space_id": space},
    )
    record(
        "outsider: direct delete_closed_space is rejected",
        status != 200,
        f"status={status} body={deleted}",
    )

    # One answer stays private; both active members' answers unlock.
    marker_a = f"P0-A-{int(time.time())}"
    marker_b = f"P0-B-{int(time.time())}"
    status, submit_a = call_rpc(
        alice,
        apikey,
        "submit_daily_answer",
        {
            "p_couple_space_id": space,
            "p_question_date": today_text,
            "p_answer": marker_a,
        },
    )
    record(
        "member A: first answer submitted and remains locked",
        status == 200
        and isinstance(submit_a, dict)
        and submit_a.get("unlocked") is False,
        f"status={status} result={submit_a}",
    )

    status, bob_view = call_rpc(
        bob, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    record(
        "partner B: cannot read A's answer before answering",
        status == 200
        and isinstance(bob_view, dict)
        and bob_view.get("partner_answer") is None
        and bob_view.get("unlocked") is False,
        f"status={status} body={bob_view}",
    )

    status, submit_b = call_rpc(
        bob,
        apikey,
        "submit_daily_answer",
        {
            "p_couple_space_id": space,
            "p_question_date": today_text,
            "p_answer": marker_b,
        },
    )
    record(
        "partner B: second active answer unlocks the day",
        status == 200
        and isinstance(submit_b, dict)
        and submit_b.get("unlocked") is True,
        f"status={status} result={submit_b}",
    )

    status, alice_view = call_rpc(
        alice, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    record(
        "member A: reads B's answer only after unlock",
        status == 200
        and isinstance(alice_view, dict)
        and alice_view.get("partner_answer") == marker_b
        and alice_view.get("unlocked") is True,
        f"status={status} body={alice_view}",
    )

    status, bob_rows = select_rows(
        bob,
        apikey,
        "couple_daily_answers",
        f"select=author_profile_id,answer&couple_space_id=eq.{space}"
        f"&question_date=eq.{today_text}",
    )
    record(
        "RLS: unlocked table read exposes only the two active answers",
        status == 200
        and isinstance(bob_rows, list)
        and {row.get("author_profile_id") for row in bob_rows}
        == {args.alice, args.bob},
        f"status={status} rows={bob_rows}",
    )

    # A rejected date remains outside the Shanghai window.
    status, future = call_rpc(
        alice,
        apikey,
        "submit_daily_answer",
        {
            "p_couple_space_id": space,
            "p_question_date": (today + dt.timedelta(days=1)).isoformat(),
            "p_answer": "future should fail",
        },
    )
    record(
        "date: future answer is rejected",
        status != 200 and "out_of_window" in str(future),
        f"status={status} body={future}",
    )

    if args.json:
        with open(args.json, "w", encoding="utf-8") as handle:
            json.dump(
                {
                    "space": space,
                    "today": today_text,
                    "results": RESULTS,
                },
                handle,
                ensure_ascii=False,
                indent=2,
            )
    return 0 if all(item["ok"] for item in RESULTS) else 1


if __name__ == "__main__":
    raise SystemExit(main())
