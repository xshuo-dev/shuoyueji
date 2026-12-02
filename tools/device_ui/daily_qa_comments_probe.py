#!/usr/bin/env python3
"""Local-only RLS/REST/Realtime probe for Daily QA comments.

Run against the Docker Supabase stack, never production. It creates a small
amount of test data and prints a JSON report; clean it up separately.
"""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone

try:
    from websockets.sync.client import connect
except Exception:  # pragma: no cover - optional dependency
    connect = None

BASE = "http://127.0.0.1:54321"
REST = BASE + "/rest/v1"
ANON = os.environ.get("LOCAL_ANON_KEY", "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH")
SPACE = "22b49682-c480-4ce5-95b6-d9ea77d9f128"
A = "d06d7115-4720-4788-ba7a-df6b3c388c13"
B = "7b763d84-9200-48dd-b57d-01f0216855ce"
C = "f2ab4a97-0285-4e65-b9f0-29665681c2a7"


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def jwt_secret() -> str:
    secret = os.environ.get("LOCAL_JWT_SECRET")
    if secret:
        return secret
    proc = subprocess.run(
        ["docker", "exec", "supabase_auth_between_us", "printenv", "GOTRUE_JWT_SECRET"],
        check=True,
        capture_output=True,
        text=True,
    )
    return proc.stdout.strip()


def mint(user_id: str) -> str:
    header = b64(json.dumps({"alg": "HS256", "typ": "JWT"}).encode())
    now = int(time.time())
    payload = b64(
        json.dumps(
            {
                "sub": user_id,
                "role": "authenticated",
                "aud": "authenticated",
                "iat": now,
                "exp": now + 3600,
            }
        ).encode()
    )
    signature = b64(
        hmac.new(
            jwt_secret().encode(),
            f"{header}.{payload}".encode(),
            hashlib.sha256,
        ).digest()
    )
    return f"{header}.{payload}.{signature}"


def request(method: str, path: str, token: str | None, body=None, prefer=None):
    headers = {"apikey": ANON, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if prefer:
        headers["Prefer"] = prefer
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(REST + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=15) as response:
            raw = response.read().decode()
            return response.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as error:
        raw = error.read().decode()
        try:
            parsed = json.loads(raw)
        except Exception:
            parsed = raw
        return error.code, parsed


def rpc(token: str, name: str, args: dict):
    return request("POST", f"/rpc/{name}", token, args)


def is_error(status: int) -> bool:
    return status >= 400


def main() -> int:
    results = {}

    def record(name, ok, detail):
        results[name] = {"ok": ok, "detail": detail}
        print(("PASS " if ok else "FAIL ") + name + ": " + json.dumps(detail, ensure_ascii=False))

    ta, tb, tc = mint(A), mint(B), mint(C)

    status, today = rpc(ta, "get_today_together", {"p_couple_space_id": SPACE})
    question = today.get("daily_question") if isinstance(today, dict) else None
    record(
        "member_today",
        status == 200 and isinstance(question, dict),
        {"status": status, "date": today.get("date") if isinstance(today, dict) else None},
    )
    qid = question.get("question_id")
    qdate = question.get("question_date")

    status, locked = request(
        "POST",
        "/entry_comments?select=id,body",
        ta,
        {
            "couple_space_id": SPACE,
            "entry_type": "daily_question",
            "entry_id": qid,
            "question_date": qdate,
            "author_profile_id": A,
            "body": "P0-LOCKED-A",
        },
        prefer="return=representation",
    )
    record("insert_before_unlock_denied", is_error(status), {"status": status, "body": locked})

    status, answer_a = rpc(
        ta,
        "submit_daily_answer",
        {"p_couple_space_id": SPACE, "p_question_date": qdate, "p_answer": "P0-COMMENT-ANSWER-A"},
    )
    record("A_answer", status == 200, {"status": status, "unlocked": answer_a.get("unlocked") if isinstance(answer_a, dict) else None})

    status, still_locked = request(
        "POST",
        "/entry_comments?select=id",
        ta,
        {
            "couple_space_id": SPACE,
            "entry_type": "daily_question",
            "entry_id": qid,
            "question_date": qdate,
            "author_profile_id": A,
            "body": "P0-STILL-LOCKED-A",
        },
        prefer="return=representation",
    )
    record("insert_after_one_answer_denied", is_error(status), {"status": status, "body": still_locked})

    status, answer_b = rpc(
        tb,
        "submit_daily_answer",
        {"p_couple_space_id": SPACE, "p_question_date": qdate, "p_answer": "P0-COMMENT-ANSWER-B"},
    )
    unlocked = isinstance(answer_b, dict) and answer_b.get("unlocked") is True
    record("B_answer_unlocks", status == 200 and unlocked, {"status": status, "unlocked": unlocked})

    status, root_rows = request(
        "POST",
        "/entry_comments?select=id,author_profile_id,body,question_date",
        ta,
        {
            "couple_space_id": SPACE,
            "entry_type": "daily_question",
            "entry_id": qid,
            "question_date": qdate,
            "author_profile_id": A,
            "body": "P0-COMMENT-ROOT-A",
        },
        prefer="return=representation",
    )
    root = root_rows[0] if isinstance(root_rows, list) and root_rows else None
    record("A_inserts_root_after_unlock", status in (200, 201) and root is not None, {"status": status, "root": root})

    status, reply_rows = request(
        "POST",
        "/entry_comments?select=id,author_profile_id,body,parent_comment_id",
        tb,
        {
            "couple_space_id": SPACE,
            "entry_type": "daily_question",
            "entry_id": qid,
            "question_date": qdate,
            "author_profile_id": B,
            "body": "P0-COMMENT-REPLY-B",
            "parent_comment_id": root.get("id") if root else None,
        },
        prefer="return=representation",
    )
    reply = reply_rows[0] if isinstance(reply_rows, list) and reply_rows else None
    record("B_inserts_reply", status in (200, 201) and reply is not None, {"status": status, "reply": reply})

    status, outsider_rows = request(
        "GET",
        f"/entry_comments?select=id,body&couple_space_id=eq.{SPACE}&entry_type=eq.daily_question&entry_id=eq.{qid}&question_date=eq.{qdate}",
        tc,
    )
    record("outsider_reads_no_comments", status == 200 and outsider_rows == [], {"status": status, "rows": outsider_rows})

    status, outsider_insert = request(
        "POST",
        "/entry_comments?select=id",
        tc,
        {
            "couple_space_id": SPACE,
            "entry_type": "daily_question",
            "entry_id": qid,
            "question_date": qdate,
            "author_profile_id": C,
            "body": "P0-OUTSIDER",
        },
        prefer="return=representation",
    )
    record("outsider_insert_denied", is_error(status), {"status": status, "body": outsider_insert})

    status, notif_b = request(
        "GET",
        f"/notifications?select=*&target_type=eq.daily_question&target_id=eq.{qid}&target_date=eq.{qdate}&target_comment_id=eq.{root.get('id') if root else ''}",
        tb,
    )
    notif_b_row = notif_b[0] if isinstance(notif_b, list) and notif_b else None
    record(
        "partner_notification_no_body",
        status == 200
        and notif_b_row is not None
        and notif_b_row.get("body") == ""
        and notif_b_row.get("actor_profile_id") == A,
        {"status": status, "notification": notif_b_row},
    )

    status, self_notif = request(
        "GET",
        f"/notifications?select=*&target_type=eq.daily_question&target_id=eq.{qid}&target_date=eq.{qdate}&target_comment_id=eq.{root.get('id') if root else ''}",
        ta,
    )
    record("commenter_does_not_self_notify", status == 200 and self_notif == [], {"status": status, "rows": self_notif})

    status, reply_notif = request(
        "GET",
        f"/notifications?select=*&target_type=eq.daily_question&target_id=eq.{qid}&target_date=eq.{qdate}&target_comment_id=eq.{reply.get('id') if reply else ''}",
        ta,
    )
    reply_notif_row = reply_notif[0] if isinstance(reply_notif, list) and reply_notif else None
    record(
        "reply_notification_no_body",
        status == 200
        and reply_notif_row is not None
        and reply_notif_row.get("body") == ""
        and reply_notif_row.get("actor_profile_id") == B
        and reply_notif_row.get("type") == "reply",
        {"status": status, "notification": reply_notif_row},
    )

    status, deleted = request(
        "PATCH",
        f"/entry_comments?id=eq.{root.get('id') if root else ''}&select=id,body,deleted_at",
        ta,
        {"deleted_at": datetime.now(timezone.utc).isoformat()},
        prefer="return=representation",
    )
    record("author_soft_deletes_root", status in (200, 204), {"status": status, "row": deleted})

    status, visible_after_delete = request(
        "GET",
        f"/entry_comments?select=id,body,deleted_at,parent_comment_id&couple_space_id=eq.{SPACE}&entry_type=eq.daily_question&entry_id=eq.{qid}&question_date=eq.{qdate}&order=created_at.asc",
        tb,
    )
    rows = visible_after_delete if isinstance(visible_after_delete, list) else []
    deleted_row = next((row for row in rows if row.get("id") == (root or {}).get("id")), None)
    reply_after = next((row for row in rows if row.get("id") == (reply or {}).get("id")), None)
    record(
        "tombstone_keeps_reply",
        status == 200
        and deleted_row is not None
        and deleted_row.get("body") == "[deleted]"
        and reply_after is not None
        and reply_after.get("body") == "P0-COMMENT-REPLY-B",
        {"status": status, "rows": rows},
    )

    def realtime_events(token: str, topic: str) -> list[dict]:
        events: list[dict] = []
        if connect is None:
            raise RuntimeError("websockets package unavailable")
        ws_url = (
            "ws://127.0.0.1:54321/realtime/v1/websocket"
            f"?apikey={ANON}&vsn=1.0.0"
        )
        with connect(ws_url) as socket:
            socket.send(
                json.dumps(
                    {
                        "topic": f"realtime:{topic}",
                        "event": "phx_join",
                        "payload": {
                            "config": {
                                "broadcast": {"self": False},
                                "presence": {"key": ""},
                                "postgres_changes": [
                                    {
                                        "event": "*",
                                        "schema": "public",
                                        "table": "entry_comments",
                                        "filter": f"couple_space_id=eq.{SPACE}",
                                    }
                                ],
                            },
                            "access_token": token,
                        },
                        "ref": 1,
                    }
                )
            )
            time.sleep(0.8)
            request(
                "POST",
                "/entry_comments",
                ta,
                {
                    "couple_space_id": SPACE,
                    "entry_type": "daily_question",
                    "entry_id": qid,
                    "question_date": qdate,
                    "author_profile_id": A,
                    "body": f"P0-COMMENT-REALTIME-{topic.upper()}",
                },
                prefer="return=minimal",
            )
            deadline = time.time() + 4
            while time.time() < deadline:
                try:
                    message = json.loads(socket.recv(timeout=1))
                except Exception:
                    continue
                if message.get("event") == "postgres_changes":
                    events.append(message.get("payload"))
                    break
        return events

    if connect is not None:
        try:
            outsider_events = realtime_events(tc, "qa-comments-outsider")
        except Exception as error:  # pragma: no cover - environment-specific
            record("outsider_realtime_no_event", False, {"error": str(error)})
        else:
            record("outsider_realtime_no_event", outsider_events == [], {"events": outsider_events})

        try:
            partner_events = realtime_events(tb, "qa-comments-partner")
        except Exception as error:  # pragma: no cover - environment-specific
            record("partner_realtime_gets_event", False, {"error": str(error)})
        else:
            rows = [
                event.get("data", {}).get("record")
                for event in partner_events
                if isinstance(event, dict)
            ]
            record(
                "partner_realtime_gets_event",
                any(isinstance(row, dict) and row.get("body", "").startswith("P0-COMMENT-REALTIME") for row in rows),
                {"events": partner_events},
            )
    else:
        record("outsider_realtime_no_event", False, {"error": "websockets package unavailable"})
        record("partner_realtime_gets_event", False, {"error": "websockets package unavailable"})

    results["question"] = {"question_id": qid, "question_date": qdate}
    results["test_comment_ids"] = {
        "root": (root or {}).get("id"),
        "reply": (reply or {}).get("id"),
    }
    failed = [name for name, row in results.items() if isinstance(row, dict) and row.get("ok") is False]
    summary = {"failed": failed, "ok": not failed}
    output_path = os.environ.get("PROBE_JSON")
    if output_path:
        with open(output_path, "w", encoding="utf-8") as handle:
            json.dump({"results": results, **summary}, handle, ensure_ascii=False, indent=2)
    print(json.dumps(summary, ensure_ascii=False))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
