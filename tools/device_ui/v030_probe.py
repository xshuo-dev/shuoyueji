#!/usr/bin/env python3
"""Verify v0.3.0 annual report / festivals / export RPCs against local Supabase.

Checks only read/count facts the database can prove; the report is compared with
direct REST row counts for the same space and year.
"""

from __future__ import annotations

import json
import os
import sys

from rls_probe import mint_token, request

RESULTS: list[dict] = []


def record(name: str, ok: bool, detail: str = "") -> None:
    RESULTS.append({"check": name, "ok": ok, "detail": detail})
    print(f"{'PASS' if ok else 'FAIL'}  {name}" + (f"  ({detail})" if detail else ""))


def rpc(token: str, apikey: str, name: str, body: dict) -> tuple[int, object]:
    status, raw = request("POST", f"/rest/v1/rpc/{name}", apikey, token, body)
    try:
        return status, json.loads(raw.decode("utf-8") or "null")
    except json.JSONDecodeError:
        return status, raw.decode("utf-8", "replace")


def get_rows(token: str, apikey: str, table: str, query: str):
    status, raw = request("GET", f"/rest/v1/{table}?{query}", apikey, token)
    try:
        return status, json.loads(raw.decode("utf-8") or "[]")
    except json.JSONDecodeError:
        return status, []


def main() -> int:
    apikey = os.environ["SUPABASE_ANON_KEY"]
    secret = os.environ["SUPABASE_JWT_SECRET"]
    space = "22b49682-c480-4ce5-95b6-d9ea77d9f128"
    alice = mint_token(secret, "7b763d84-9200-48dd-b57d-01f0216855ce")
    outsider = mint_token(secret, "ef620b41-487d-4536-9559-3c780cdd7601")

    status, report = rpc(alice, apikey, "get_annual_report",
                         {"p_couple_space_id": space, "p_year": 2026})
    record("report: returns 2026", status == 200 and report.get("year") == 2026,
           f"status={status}")

    _, photos = get_rows(
        alice, apikey, "couple_cover_photos",
        f"couple_space_id=eq.{space}&deleted_at=is.null&select=id,created_at",
    )
    expected_photos = sum(
        1 for item in photos if str(item.get("created_at", "")).startswith("2026")
    )
    record("report: photo count matches direct rows",
           report.get("photos_count") == expected_photos,
           f"report={report.get('photos_count')} direct={expected_photos}")

    _, wishes = get_rows(
        alice, apikey, "couple_bucket_items",
        f"couple_space_id=eq.{space}&deleted_at=is.null&select=id,completed_at",
    )
    expected_done = sum(
        1 for item in wishes
        if item.get("completed_at") and str(item["completed_at"]).startswith("2026")
    )
    record("report: completed wish count matches direct rows",
           report.get("completed_wishes_count") == expected_done,
           f"report={report.get('completed_wishes_count')} direct={expected_done}")

    months = report.get("months") or {}
    record("report: months are a real 1-12 map",
           isinstance(months, dict)
           and all(1 <= int(key) <= 12 for key in months),
           f"months={months}")

    status, bad_year = rpc(alice, apikey, "get_annual_report",
                           {"p_couple_space_id": space, "p_year": 1900})
    record("report: impossible year is rejected",
           status == 400 and "invalid_report_year" in str(bad_year),
           f"status={status}")

    status, festivals = rpc(alice, apikey, "get_upcoming_festivals",
                            {"p_couple_space_id": space, "p_days": 400})
    titles = {item.get("title") for item in festivals} if isinstance(festivals, list) else set()
    record("festivals: fixed couple days are present",
           status == 200 and "情人节" in titles and "圣诞节" in titles,
           f"count={len(festivals) if isinstance(festivals, list) else festivals}")
    record("festivals: sorted with non-negative days_until",
           isinstance(festivals, list)
           and all(item.get("days_until", -1) >= 0 for item in festivals)
           and all(
               str(festivals[i].get("date")) <= str(festivals[i + 1].get("date"))
               for i in range(len(festivals) - 1)
           ),
           f"dates={[item.get('date') for item in festivals][:4]}")

    # A birthday on the profile must surface through the birthday source.
    request("PATCH", f"/rest/v1/profiles?id=eq.7b763d84-9200-48dd-b57d-01f0216855ce",
            apikey, alice, {"birthday": "1999-11-08"})
    status, with_birthday = rpc(alice, apikey, "get_upcoming_festivals",
                                {"p_couple_space_id": space, "p_days": 400})
    sources = {item.get("source") for item in with_birthday} if isinstance(with_birthday, list) else set()
    record("festivals: profile birthday is included when set",
           status == 200 and "birthday" in sources, f"sources={sorted(sources)}")
    request("PATCH", f"/rest/v1/profiles?id=eq.7b763d84-9200-48dd-b57d-01f0216855ce",
            apikey, alice, {"birthday": None})

    status, bundle = rpc(alice, apikey, "export_memory_bundle",
                         {"p_couple_space_id": space})
    checksum = bundle.get("checksum_sha256") if isinstance(bundle, dict) else ""
    record("export: bundle has a 64-char sha256 checksum",
           status == 200 and isinstance(checksum, str) and len(checksum) == 64,
           f"status={status} checksum={checksum[:12]}…")
    payload = bundle.get("payload", {}) if isinstance(bundle, dict) else {}
    record("export: bundle carries the real record groups",
           all(key in payload for key in
               ("notes", "cover_photos", "calendar_events", "anniversaries",
                "bucket_items", "time_letters", "timeline")),
           f"keys={sorted(payload.keys())}")

    # Sealed letters must never leak their body through the export.
    status, letter = rpc(alice, apikey, "create_time_letter",
                         {"p_couple_space_id": space,
                          "p_body": "留给未来的话",
                          "p_deliver_at": "2027-06-01T00:00:00+00:00"})
    letter_id = letter.get("id") if isinstance(letter, dict) else None
    status, sealed_bundle = rpc(alice, apikey, "export_memory_bundle",
                                {"p_couple_space_id": space})
    sealed_payload = sealed_bundle.get("payload", {}) if isinstance(sealed_bundle, dict) else {}
    sealed_letter = next(
        (item for item in sealed_payload.get("time_letters", [])
         if item.get("id") == letter_id),
        None,
    )
    record("export: sealed letter keeps metadata but no body",
           status == 200 and sealed_letter is not None
           and sealed_letter.get("sealed") is True
           and sealed_letter.get("body") is None,
           f"letter={sealed_letter}")
    rpc(alice, apikey, "delete_time_letter", {"p_letter_id": letter_id})

    status, _ = rpc(outsider, apikey, "get_annual_report",
                    {"p_couple_space_id": space, "p_year": 2026})
    record("report: outsider blocked", status == 403, f"status={status}")
    status, _ = rpc(outsider, apikey, "get_upcoming_festivals",
                    {"p_couple_space_id": space})
    record("festivals: outsider blocked", status == 403, f"status={status}")
    status, _ = rpc(outsider, apikey, "export_memory_bundle",
                    {"p_couple_space_id": space})
    record("export: outsider blocked", status == 403, f"status={status}")

    passed = sum(1 for item in RESULTS if item["ok"])
    print(f"\n{passed}/{len(RESULTS)} checks passed")
    out = "docs/agent_handoff/v030_evidence/results.json"
    try:
        with open(out, "w", encoding="utf-8") as handle:
            json.dump({"checks": RESULTS}, handle, ensure_ascii=False, indent=2)
    except OSError:
        pass
    return 0 if passed == len(RESULTS) else 1


if __name__ == "__main__":
    sys.exit(main())
