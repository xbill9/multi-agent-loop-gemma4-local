#!/bin/bash
# What the content builder is sent, and what it costs: three arms, each on a freshly started stack,
# 6 topics x SMOKE_REPS (default 2), appended to results/builder-context.jsonl.
#   one-round-full    the codelab as is (whole session forwarded to the builder)
#   two-round-full    JUDGE_FAIL_FIRST=1: the first verdict is a fixed fail, so research runs twice
#   two-round-final   as above, and BUILDER_CONTEXT=final: request + last research + one-line verdict
# Needs llama-server up (make serve).
set -u
cd "$(dirname "$0")/.."
mkdir -p results logs
OUT=${OUT:-results/builder-context.jsonl}
export SMOKE_REPS=${SMOKE_REPS:-2} SMOKE_OUT=$OUT
TOPICS=("the history of the Erie Canal" "how vaccines train the immune system"
  "the basics of photosynthesis" "the French Revolution" "how TCP congestion control works"
  "the life cycle of stars")

arm() {  # name, then env assignments for the stack
  local name=$1; shift
  fuser -k 8000/tcp 8001/tcp 8002/tcp 8003/tcp 8004/tcp >/dev/null 2>&1; sleep 2
  env "$@" setsid ./run_local.sh > "logs/stack-$name.out" 2>&1 < /dev/null &
  for _ in $(seq 120); do grep -q "Web app" "logs/stack-$name.out" && break; sleep 1; done
  echo "== $name ($*)"
  SMOKE_ARM=$name python3 scripts/smoke.py "${TOPICS[@]}"
}

arm one-round-full JUDGE_FAIL_FIRST=0 BUILDER_CONTEXT=full
arm two-round-full JUDGE_FAIL_FIRST=1 BUILDER_CONTEXT=full
arm two-round-final JUDGE_FAIL_FIRST=1 BUILDER_CONTEXT=final
fuser -k 8000/tcp 8001/tcp 8002/tcp 8003/tcp 8004/tcp >/dev/null 2>&1
