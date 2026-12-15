"""Summarize results/builder-context.jsonl (scripts/builder_context.sh) per arm, and pair the two
two-round arms by topic and repeat.

    python3 scripts/builder_report.py [results/builder-context.jsonl]
"""

import json
import statistics
import sys
from collections import defaultdict

ARMS = [
    "one-round-full",
    "two-round-full",
    "two-round-final",
    "two-round-final-feedback",
]


def rng(xs):
    return f"{min(xs)}-{max(xs)}" if xs else "-"


def main(path: str) -> None:
    with open(path) as fh:
        rows = [json.loads(line) for line in fh]
    by_arm = defaultdict(list)
    for r in rows:
        by_arm[r["arm"]].append(r)

    print(
        "| Arm | Runs | Rounds as intended | Course with H1+H2 | Builder prompt tokens, median (range) "
        "| Seconds, median (range) | Course chars, median | Numbers in course, median |"
    )
    print("| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for arm in ARMS:
        rs = by_arm.get(arm, [])
        if not rs:
            continue
        want = 1 if arm.startswith("one") else 2
        toks = [r["builder_prompt_tokens"][0] for r in rs if r["builder_prompt_tokens"]]
        secs = [r["seconds"] for r in rs]
        print(
            f"| {arm} | {len(rs)} | {sum(r['rounds'] == want for r in rs)}/{len(rs)} "
            f"| {sum(bool(r['h1'] and r['h2']) for r in rs)}/{len(rs)} "
            f"| {statistics.median(toks):.0f} ({rng(toks)}) "
            f"| {statistics.median(secs):.1f} ({rng(secs)}) "
            f"| {statistics.median(r['course_chars'] for r in rs):.0f} "
            f"| {statistics.median(r['numbers'] for r in rs):.0f} |"
        )
        extra = [
            len(r["builder_prompt_tokens"]) - 1
            for r in rs
            if len(r["builder_prompt_tokens"]) > 1
        ]
        if extra:
            print(f"|  | builder retried an empty turn in {len(extra)} run(s) |")

    # Pair two-round arms: same topic, same repeat order.
    full = defaultdict(list)
    final = defaultdict(list)
    for r in by_arm.get("two-round-full", []):
        full[r["topic"]].append(r)
    for r in by_arm.get("two-round-final", []):
        final[r["topic"]].append(r)
    diffs, num_diffs = [], []
    for topic in full:
        for a, b in zip(full[topic], final.get(topic, [])):
            if a["builder_prompt_tokens"] and b["builder_prompt_tokens"]:
                diffs.append(
                    a["builder_prompt_tokens"][0] - b["builder_prompt_tokens"][0]
                )
                num_diffs.append(b["numbers"] - a["numbers"])
    if diffs:
        print(
            f"\nPaired two-round runs: {len(diffs)}. Builder prompt tokens saved by final-only: "
            f"median {statistics.median(diffs):.0f}, range {rng(diffs)}, "
            f"fewer in {sum(d > 0 for d in diffs)} of {len(diffs)}."
        )
        print(
            f"Numbers in course, final-only minus full: median {statistics.median(num_diffs):.1f}, "
            f"range {rng(num_diffs)}, more in {sum(d > 0 for d in num_diffs)}, "
            f"fewer in {sum(d < 0 for d in num_diffs)}, equal in {sum(d == 0 for d in num_diffs)}."
        )


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "results/builder-context.jsonl")
