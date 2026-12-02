#!/usr/bin/env python3
"""Verify v0.2.0 shared-memory RPCs/RLS against the local Supabase.

Two phases because "time passes" needs a database-side clock change:

  phase=sealed     creates a future letter + bucket items, checks sealed access,
                   optimistic-lock conflicts, timeline aggregation.
  (then the operator moves deliver_at into the past with psql -- local dev only)
  phase=delivered  checks the partner can now read/open the letter and that the
                   author can no longer edit it.

  $env:SUPABASE_ANON_KEY / $env:SUPABASE_JWT_SECRET as in v017_probe.py
  python tools/device_ui/v020_probe.py --phase sealed --space ... --alice ... \
      --bob ... --outsider ... --state docs/agent_handoff/v020_evidence/state.json
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import sys

from rls_probe import mint_token, request

RESULTS: list[dict] = []


def record(name: str, ok: bool, detail: str = "") -> None:
    RESULTS.append({"check": name, "ok": ok, "detail": detail})
    print(f"{'PASS' if ok else 'FAIL'}  {name}" + (f"  ({detail})" if detail else ""))


def call_rpc(token: str, apikey: str, name: str, body: dict) -> tuple[int, object]:
    status, raw = request("POST", f"/rest/v1/rpc/{name}", apikey, token, body)
    try:
        return status, json.loads(raw.decode("utf-8") or "null")
    except json.JSONDecodeError:
        return status, raw.decode("utf-8", "replace")


def select(token: str, apikey: str, table: str, query: str) -> tuple[int, object]:
    status, raw = request("GET", f"/rest/v1/{table}?{query}", apikey, token)
    try:
        return status, json.loads(raw.decode("utf-8") or "null")
    except json.JSONDecodeError:
        return status, raw.decode("utf-8", "replace")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", required=True, choices=["sealed", "delivered"])
    parser.add_argument("--space", required=True)
    parser.add_argument("--alice", required=True)
    parser.add_argument("--bob", required=True)
    parser.add_argument("--outsider", required=True)
    parser.add_argument("--state", required=True)
    parser.add_argument("--letter", default="")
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

    if args.phase == "sealed":
        now = dt.datetime.now(dt.timezone.utc)
        deliver = (now + dt.timedelta(hours=2)).isoformat()

        # ── time letter: sealed ────────────────────────────────────────
        status, letter = call_rpc(
            alice, apikey, "create_time_letter",
            {"p_couple_space_id": space,
             "p_body": "两年后的我们，还记得今天吗？",
             "p_title": "给未来的你",
             "p_deliver_at": deliver},
        )
        record("letter: author can create a future letter",
               status == 200 and isinstance(letter, dict), f"status={status}")
        letter_id = letter.get("id") if isinstance(letter, dict) else None

        status, bob_rows = select(
            bob, apikey, "couple_time_letters", f"couple_space_id=eq.{space}"
        )
        record("letter: sealed letter is invisible to the partner via RLS",
               status == 200 and bob_rows == [], f"rows={bob_rows}")

        status, bob_list = call_rpc(
            bob, apikey, "list_time_letters", {"p_couple_space_id": space}
        )
        record("letter: partner list hides the sealed letter",
               status == 200 and bob_list == [], f"list={bob_list}")

        status, sealed_open = call_rpc(
            bob, apikey, "open_time_letter", {"p_letter_id": letter_id}
        )
        record("letter: partner cannot open before delivery",
               status == 400 and "letter_still_sealed" in str(sealed_open),
               f"status={status} body={sealed_open}")

        status, summary = call_rpc(
            bob, apikey, "time_letter_summary", {"p_couple_space_id": space}
        )
        record("letter: summary shows a sealed incoming count",
               status == 200 and summary.get("sealed_incoming", 0) >= 1,
               f"summary={summary}")

        status, list_alice = call_rpc(
            alice, apikey, "list_time_letters", {"p_couple_space_id": space}
        )
        mine = [item for item in list_alice if item.get("is_mine")] if isinstance(list_alice, list) else []
        record("letter: author sees own sealed letter with body",
               status == 200 and bool(mine) and mine[0].get("body") is not None,
               f"mine={len(mine)}")

        # ── time letter: edit rules + conflict ────────────────────────
        status, updated = call_rpc(
            alice, apikey, "update_time_letter",
            {"p_letter_id": letter_id, "p_expected_revision": 1,
             "p_body": "两年后的我们，还记得今天吗？今天风很温柔。"},
        )
        record("letter: author edits before delivery", status == 200
               and isinstance(updated, dict) and updated.get("revision") == 2,
               f"status={status}")

        status, conflict = call_rpc(
            alice, apikey, "update_time_letter",
            {"p_letter_id": letter_id, "p_expected_revision": 1,
             "p_body": "stale edit"},
        )
        record("letter: stale revision is rejected", status == 400
               and "letter_conflict" in str(conflict), f"status={status}")

        status, _ = call_rpc(
            bob, apikey, "update_time_letter",
            {"p_letter_id": letter_id, "p_expected_revision": 2,
             "p_body": "partner rewrite"},
        )
        record("letter: partner cannot edit", status == 403, f"status={status}")

        status, _ = call_rpc(
            outsider, apikey, "open_time_letter", {"p_letter_id": letter_id}
        )
        record("letter: outsider cannot open", status == 403, f"status={status}")

        # ── 100 things ────────────────────────────────────────────────
        status, item = call_rpc(
            alice, apikey, "create_bucket_item",
            {"p_couple_space_id": space, "p_title": "一起看一场雪"},
        )
        record("bucket: create", status == 200 and isinstance(item, dict),
               f"status={status}")
        item_id = item.get("id") if isinstance(item, dict) else None

        status, bob_list = select(
            bob, apikey, "couple_bucket_items",
            f"couple_space_id=eq.{space}&select=id,title,revision",
        )
        record("bucket: partner reads the shared list", status == 200
               and isinstance(bob_list, list) and len(bob_list) == 1,
               f"rows={len(bob_list) if isinstance(bob_list, list) else bob_list}")

        status, stale = call_rpc(
            bob, apikey, "update_bucket_item",
            {"p_item_id": item_id, "p_expected_revision": 99, "p_title": "一起看雪"},
        )
        record("bucket: stale edit is a conflict", status == 400
               and "bucket_conflict" in str(stale), f"status={status}")

        status, completed = call_rpc(
            bob, apikey, "update_bucket_item",
            {"p_item_id": item_id, "p_expected_revision": 1, "p_completed": True},
        )
        record("bucket: partner completes with current revision", status == 200
               and completed.get("completed_at") is not None
               and completed.get("completed_by") == args.bob,
               f"status={status}")

        status, with_photo = call_rpc(
            alice, apikey, "update_bucket_item",
            {"p_item_id": item_id, "p_expected_revision": 2,
             "p_photo_path": f"{space}/{item_id}.jpg"},
        )
        record("bucket: completion photo can be attached", status == 200
               and with_photo.get("photo_path") is not None, f"status={status}")

        status, progress = call_rpc(
            bob, apikey, "bucket_progress", {"p_couple_space_id": space}
        )
        record("bucket: progress counts totals and completions",
               status == 200 and progress.get("total") == 1
               and progress.get("completed") == 1, f"progress={progress}")

        status, _ = call_rpc(
            outsider, apikey, "create_bucket_item",
            {"p_couple_space_id": space, "p_title": "outsider item"},
        )
        record("bucket: outsider cannot create", status == 403, f"status={status}")

        # ── timeline ─────────────────────────────────────────────────
        status, timeline = call_rpc(
            alice, apikey, "get_memory_timeline",
            {"p_couple_space_id": space},
        )
        kinds = {entry.get("kind") for entry in timeline} if isinstance(timeline, list) else set()
        record("timeline: aggregates the couple's real records", status == 200
               and isinstance(timeline, list) and len(timeline) >= 1
               and kinds.issubset({"note", "event", "anniversary", "photo", "wish_completed"}),
               f"status={status} kinds={sorted(kinds)}")
        record("timeline: completed bucket item appears",
               "wish_completed" in kinds, f"kinds={sorted(kinds)}")

        status, filtered = call_rpc(
            alice, apikey, "get_memory_timeline",
            {"p_couple_space_id": space, "p_year": 2026, "p_month": 10},
        )
        ok = status == 200 and isinstance(filtered, list) and all(
            str(entry.get("occurred_on", "")).startswith("2026-10")
            for entry in filtered
        )
        record("timeline: year/month filter is exact", ok,
               f"rows={len(filtered) if isinstance(filtered, list) else filtered}")

        status, _ = call_rpc(
            outsider, apikey, "get_memory_timeline",
            {"p_couple_space_id": space},
        )
        record("timeline: outsider blocked", status == 403, f"status={status}")

        with open(args.state, "w", encoding="utf-8") as handle:
            json.dump({"letter_id": letter_id, "item_id": item_id,
                       "space": space}, handle, ensure_ascii=False)

    else:  # delivered
        letter_id = args.letter
        status, bob_rows = select(
            bob, apikey, "couple_time_letters", f"id=eq.{letter_id}"
        )
        record("letter: delivered letter is visible to the partner",
               status == 200 and isinstance(bob_rows, list) and len(bob_rows) == 1,
               f"rows={len(bob_rows) if isinstance(bob_rows, list) else bob_rows}")

        status, bob_list = call_rpc(
            bob, apikey, "list_time_letters", {"p_couple_space_id": space}
        )
        unlocked = [item for item in bob_list
                    if item.get("id") == letter_id and item.get("sealed") is False
                    and item.get("body")]
        record("letter: delivered list exposes the body", status == 200
               and bool(unlocked), f"items={len(bob_list) if isinstance(bob_list, list) else bob_list}")

        status, opened = call_rpc(
            bob, apikey, "open_time_letter", {"p_letter_id": letter_id}
        )
        record("letter: partner opens after delivery and opened_at is stamped",
               status == 200 and isinstance(opened, dict)
               and opened.get("opened_at") is not None, f"status={status}")

        status, edit = call_rpc(
            alice, apikey, "update_time_letter",
            {"p_letter_id": letter_id, "p_expected_revision": 2,
             "p_body": "too late"},
        )
        record("letter: delivered letter can no longer be edited",
               status == 400 and "letter_already_delivered" in str(edit),
               f"status={status}")

        status, summary = call_rpc(
            alice, apikey, "time_letter_summary", {"p_couple_space_id": space}
        )
        record("letter: summary reflects the opened letter",
               status == 200 and summary.get("opened", 0) >= 1,
               f"summary={summary}")

    passed = sum(1 for r in RESULTS if r["ok"])
    print(f"\n{passed}/{len(RESULTS)} checks passed")
    if args.state:
        results_path = args.state.replace("state.json", f"results_{args.phase}.json")
        try:
            with open(results_path, "w", encoding="utf-8") as handle:
                json.dump({"phase": args.phase, "checks": RESULTS}, handle,
                          ensure_ascii=False, indent=2)
        except OSError:
            pass
    return 0 if passed == len(RESULTS) else 1


if __name__ == "__main__":
    sys.exit(main())
