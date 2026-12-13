"""End-to-end check of the running stack (./run_local.sh): one course request per topic through the
web app on :8000, then the orchestrator's session is read back and scored by code.

    python3 scripts/smoke.py ["topic" ...]

Per topic: seconds, research rounds, whether the researcher called search_wikipedia, the judge's last
status (and whether it was valid JSON), and whether the course has an H1 and at least one H2.
"""

import json
import sys
import time

import httpx

APP, ORCH = "http://localhost:8000", "http://localhost:8004"
TOPICS = sys.argv[1:] or [
    "the history of the Erie Canal",
    "how vaccines train the immune system",
    "the basics of photosynthesis",
]


def run(topic: str, user: str) -> dict:
    t0 = time.monotonic()
    course = ""
    with httpx.stream("POST", f"{APP}/api/chat_stream", timeout=900,
                      json={"message": f"Create a short course about {topic}.", "user_id": user}) as r:
        r.raise_for_status()
        for line in r.iter_lines():
            if line.strip():
                ev = json.loads(line)
                if ev.get("type") == "result":
                    course = ev.get("text", "")
    secs = time.monotonic() - t0
    sid = httpx.get(f"{ORCH}/apps/orchestrator/users/{user}/sessions").json()[-1]["id"]
    s = httpx.get(f"{ORCH}/apps/orchestrator/users/{user}/sessions/{sid}").json()
    calls = [p["functionCall"]["name"] for e in s["events"] if e["author"] == "researcher"
             for p in (e.get("content") or {}).get("parts") or [] if p.get("functionCall")]
    rounds = sum(1 for e in s["events"] if e["author"] == "escalation_checker")
    fb = s["state"].get("judge_feedback")
    lines = course.splitlines()
    return {
        "topic": topic,
        "seconds": round(secs, 1),
        "rounds": rounds,
        "wiki_calls": calls.count("search_wikipedia"),
        "judge": fb.get("status") if isinstance(fb, dict) else "not-json",
        "course_chars": len(course),
        "h1": any(ln.startswith("# ") for ln in lines),
        "h2": sum(ln.startswith("## ") for ln in lines),
    }


def main() -> int:
    stamp = int(time.time())
    rows = [run(t, f"smoke-{stamp}-{i}") for i, t in enumerate(TOPICS)]
    for row in rows:
        print(json.dumps(row))
    ok = [r for r in rows if r["course_chars"] and r["h1"] and r["h2"] and r["wiki_calls"]]
    print(f"{len(ok)} of {len(rows)} topics: course with H1 and H2, researcher searched Wikipedia")
    return 0 if len(ok) == len(rows) else 1


if __name__ == "__main__":
    sys.exit(main())
