#!/usr/bin/env python3
"""Verify v0.1.7 light-interaction RPCs and RLS against the local Supabase.

Local-only tool: mints HS256 JWTs with the local JWT secret for three profiles
(two partners + one outsider), then exercises the same PostgREST endpoints the
Flutter app uses. No secrets are printed or written to disk.

  $env:SUPABASE_ANON_KEY = docker exec supabase_kong_between_us printenv SUPABASE_ANON_KEY
  $env:SUPABASE_JWT_SECRET = docker exec supabase_auth_between_us printenv GOTRUE_JWT_SECRET
  python tools/device_ui/v017_probe.py --space <uuid> --alice <uuid> --bob <uuid> --outsider <uuid> [--json out.json]
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import sys
import uuid

from rls_probe import BASE, mint_token, request

RESULTS: list[dict] = []


def record(name: str, ok: bool, detail: str = "") -> None:
    RESULTS.append({"check": name, "ok": ok, "detail": detail})
    print(f"{'PASS' if ok else 'FAIL'}  {name}" + (f"  ({detail})" if detail else ""))


def call_rpc(token: str, apikey: str, name: str, body: dict) -> tuple[int, object]:
    status, raw = request(
        "POST", f"/rest/v1/rpc/{name}", apikey, token, body
    )
    try:
        parsed = json.loads(raw.decode("utf-8") or "null")
    except json.JSONDecodeError:
        parsed = raw.decode("utf-8", "replace")
    return status, parsed


def select(token: str, apikey: str, table: str, query: str) -> tuple[int, object]:
    status, raw = request("GET", f"/rest/v1/{table}?{query}", apikey, token)
    try:
        return status, json.loads(raw.decode("utf-8") or "null")
    except json.JSONDecodeError:
        return status, raw.decode("utf-8", "replace")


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
    today = dt.date.today().isoformat()
    request_id = str(uuid.uuid4())

    # ── 想你了 ─────────────────────────────────────────────────────────
    status, first = call_rpc(
        alice, apikey, "send_couple_miss",
        {"p_couple_space_id": space, "p_client_request_id": request_id,
         "p_note": "probe miss"},
    )
    record("miss: partner can send", status == 200 and isinstance(first, dict),
           f"status={status}")
    miss_id = first.get("id") if isinstance(first, dict) else None

    status, retry = call_rpc(
        alice, apikey, "send_couple_miss",
        {"p_couple_space_id": space, "p_client_request_id": request_id,
         "p_note": "probe miss"},
    )
    record(
        "miss: same client_request_id is idempotent",
        status == 200 and isinstance(retry, dict) and retry.get("id") == miss_id,
        f"status={status}",
    )

    status, limited = call_rpc(
        alice, apikey, "send_couple_miss",
        {"p_couple_space_id": space,
         "p_client_request_id": str(uuid.uuid4()), "p_note": "too soon"},
    )
    record(
        "miss: second send within 60s is rate limited",
        status == 400 and "miss_rate_limited" in str(limited),
        f"status={status} body={limited}",
    )

    status, seen = call_rpc(
        bob, apikey, "mark_couple_misses_seen", {"p_couple_space_id": space}
    )
    record("miss: recipient marks unseen rows seen", status == 200 and seen == 1,
           f"status={status} seen={seen}")

    status, seen_again = call_rpc(
        bob, apikey, "mark_couple_misses_seen", {"p_couple_space_id": space}
    )
    record("miss: marking twice is a no-op", status == 200 and seen_again == 0,
           f"seen={seen_again}")

    status, _ = call_rpc(
        outsider, apikey, "send_couple_miss",
        {"p_couple_space_id": space, "p_client_request_id": str(uuid.uuid4())},
    )
    record("miss: outsider cannot send", status == 403, f"status={status}")

    status, outsider_rows = select(
        outsider, apikey, "couple_misses", f"couple_space_id=eq.{space}"
    )
    record("miss: outsider cannot read", status == 200 and outsider_rows == [],
           f"status={status} rows={outsider_rows}")

    status, alice_rows = select(
        alice, apikey, "couple_misses", f"couple_space_id=eq.{space}&select=id"
    )
    record("miss: partner can read own space", status == 200
           and isinstance(alice_rows, list) and len(alice_rows) >= 1,
           f"rows={len(alice_rows) if isinstance(alice_rows, list) else alice_rows}")

    # ── 今日心情 ───────────────────────────────────────────────────────
    status, mood = call_rpc(
        alice, apikey, "set_couple_mood",
        {"p_couple_space_id": space, "p_mood_date": today, "p_mood_key": "missing",
         "p_note": "共享心情", "p_visibility": "shared"},
    )
    record("mood: shared mood saved", status == 200 and isinstance(mood, dict),
           f"status={status}")

    status, bob_view = select(
        bob, apikey, "couple_moods",
        f"couple_space_id=eq.{space}&author_profile_id=eq.{args.alice}",
    )
    record("mood: partner reads shared mood", status == 200
           and isinstance(bob_view, list) and len(bob_view) == 1,
           f"rows={len(bob_view) if isinstance(bob_view, list) else bob_view}")

    status, _ = call_rpc(
        alice, apikey, "set_couple_mood",
        {"p_couple_space_id": space, "p_mood_date": today, "p_mood_key": "quiet",
         "p_note": "私密心情", "p_visibility": "private"},
    )
    status, bob_private = select(
        bob, apikey, "couple_moods",
        f"couple_space_id=eq.{space}&author_profile_id=eq.{args.alice}",
    )
    record("mood: private mood hidden from partner", status == 200
           and bob_private == [], f"rows={bob_private}")

    status, alice_private = select(
        alice, apikey, "couple_moods",
        f"couple_space_id=eq.{space}&author_profile_id=eq.{args.alice}",
    )
    record("mood: author still reads own private mood", status == 200
           and isinstance(alice_private, list) and len(alice_private) == 1,
           f"rows={len(alice_private) if isinstance(alice_private, list) else alice_private}")

    status, _ = call_rpc(
        outsider, apikey, "set_couple_mood",
        {"p_couple_space_id": space, "p_mood_date": today, "p_mood_key": "happy",
         "p_visibility": "shared"},
    )
    record("mood: outsider cannot write", status == 403, f"status={status}")

    status, withdrawn = call_rpc(
        alice, apikey, "withdraw_couple_mood",
        {"p_couple_space_id": space, "p_mood_date": today},
    )
    status_after, remaining = select(
        alice, apikey, "couple_moods",
        f"couple_space_id=eq.{space}&author_profile_id=eq.{args.alice}",
    )
    record("mood: withdraw removes own row", status == 200 and withdrawn is True
           and remaining == [], f"status={status} remaining={remaining}")

    # ── 每日恋爱问答 ───────────────────────────────────────────────────
    status, question = call_rpc(
        alice, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    ok = (status == 200 and isinstance(question, dict)
          and question.get("prompt") and question.get("my_answer") is None
          and question.get("partner_answer") is None
          and question.get("unlocked") is False)
    record("qa: question assigned before answers", ok,
           f"status={status} unlocked={question.get('unlocked') if isinstance(question, dict) else question}")

    status, submitted = call_rpc(
        alice, apikey, "submit_daily_answer",
        {"p_couple_space_id": space, "p_question_date": today,
         "p_answer": "Alice 的回答"},
    )
    record("qa: alice submits", status == 200
           and isinstance(submitted, dict) and submitted.get("answered_count") == 1
           and submitted.get("unlocked") is False,
           f"status={status} body={submitted}")

    status, bob_question = call_rpc(
        bob, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    record("qa: partner answer stays locked after one submission",
           status == 200 and bob_question.get("partner_answer") is None
           and bob_question.get("unlocked") is False,
           f"unlocked={bob_question.get('unlocked') if isinstance(bob_question, dict) else bob_question}")

    status, bob_direct = select(
        bob, apikey, "couple_daily_answers",
        f"couple_space_id=eq.{space}&question_date=eq.{today}",
    )
    record("qa: direct table read exposes only own answer", status == 200
           and isinstance(bob_direct, list) and bob_direct == [],
           f"rows={bob_direct}")

    status, submitted_b = call_rpc(
        bob, apikey, "submit_daily_answer",
        {"p_couple_space_id": space, "p_question_date": today,
         "p_answer": "Bob 的回答"},
    )
    record("qa: bob submits and unlock flips", status == 200
           and isinstance(submitted_b, dict) and submitted_b.get("answered_count") == 2
           and submitted_b.get("unlocked") is True,
           f"status={status} body={submitted_b}")

    status, unlocked = call_rpc(
        alice, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    record("qa: both answers visible once unlocked",
           status == 200 and unlocked.get("unlocked") is True
           and unlocked.get("partner_answer") == "Bob 的回答",
           f"partner_answer={unlocked.get('partner_answer') if isinstance(unlocked, dict) else unlocked}")

    status, both_rows = select(
        alice, apikey, "couple_daily_answers",
        f"couple_space_id=eq.{space}&question_date=eq.{today}",
    )
    record("qa: unlocked answers readable by both", status == 200
           and isinstance(both_rows, list) and len(both_rows) == 2,
           f"rows={len(both_rows) if isinstance(both_rows, list) else both_rows}")

    status, edited = call_rpc(
        alice, apikey, "submit_daily_answer",
        {"p_couple_space_id": space, "p_question_date": today,
         "p_answer": "改答案"},
    )
    record("qa: editing after unlock is rejected",
           status == 400 and "answers_already_unlocked" in str(edited),
           f"status={status} body={edited}")

    status, _ = call_rpc(
        outsider, apikey, "get_daily_question", {"p_couple_space_id": space}
    )
    record("qa: outsider cannot read the daily question", status == 403,
           f"status={status}")

    status, history = call_rpc(
        alice, apikey, "list_daily_qa_history", {"p_couple_space_id": space}
    )
    record("qa: history returns a json array", status == 200
           and isinstance(history, list), f"status={status}")

    # ── 今日彼此 ───────────────────────────────────────────────────────
    status, together_empty = call_rpc(
        alice, apikey, "get_today_together", {"p_couple_space_id": space}
    )
    record(
        "today: withdrawn mood leaves an empty summary",
        status == 200
        and together_empty.get("my_mood") is None
        and together_empty.get("partner_mood") is None,
        f"status={status}",
    )

    call_rpc(
        alice, apikey, "set_couple_mood",
        {"p_couple_space_id": space, "p_mood_date": today,
         "p_mood_key": "grateful", "p_visibility": "shared"},
    )
    call_rpc(
        bob, apikey, "set_couple_mood",
        {"p_couple_space_id": space, "p_mood_date": today,
         "p_mood_key": "happy", "p_visibility": "shared"},
    )
    status, together = call_rpc(
        alice, apikey, "get_today_together", {"p_couple_space_id": space}
    )
    ok = (
        status == 200
        and isinstance(together, dict)
        and together.get("date") == today
        and together.get("daily_question", {}).get("unlocked") is True
        and together.get("my_mood") is not None
        and together.get("partner_mood") is not None
        and together["partner_mood"].get("mood_key") == "happy"
    )
    record(
        "today: summary assembles shared moods and question",
        ok,
        f"status={status} partner_mood={together.get('partner_mood') if isinstance(together, dict) else together}",
    )

    call_rpc(
        bob, apikey, "set_couple_mood",
        {"p_couple_space_id": space, "p_mood_date": today,
         "p_mood_key": "quiet", "p_visibility": "private"},
    )
    status, together_private = call_rpc(
        alice, apikey, "get_today_together", {"p_couple_space_id": space}
    )
    record(
        "today: private partner mood stays hidden",
        status == 200 and together_private.get("partner_mood") is None,
        f"status={status}",
    )

    status, _ = call_rpc(
        outsider, apikey, "get_today_together", {"p_couple_space_id": space}
    )
    record("today: outsider blocked", status == 403, f"status={status}")

    passed = sum(1 for r in RESULTS if r["ok"])
    print(f"\n{passed}/{len(RESULTS)} checks passed")
    if args.json:
        with open(args.json, "w", encoding="utf-8") as handle:
            json.dump({"space": space, "checks": RESULTS}, handle,
                      ensure_ascii=False, indent=2)
    return 0 if passed == len(RESULTS) else 1


if __name__ == "__main__":
    sys.exit(main())
