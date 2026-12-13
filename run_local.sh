#!/bin/bash
# Start the four agents and the web app on this machine. Every LLM call goes to
# Gemma 4 on llama-server at $GEMMA_API (start it first: make serve).
cd "$(dirname "$0")"
LOGS=$PWD/logs; mkdir -p "$LOGS"
fuser -k 8000/tcp 8001/tcp 8002/tcp 8003/tcp 8004/tcp 2>/dev/null

export GEMMA_MODEL=${GEMMA_MODEL:-gemma-4-e2b}
export GEMMA_API=${GEMMA_API:-http://127.0.0.1:8080/v1}
unset GOOGLE_CLOUD_PROJECT  # no Cloud Trace export from the web app
curl -sf "${GEMMA_API%/v1}/health" >/dev/null || { echo "llama-server not answering at $GEMMA_API; run make serve"; exit 1; }

start() {  # name dir port [--a2a]
  (cd "agents/$2" && exec python3 adk_app.py --host 127.0.0.1 --port "$3" $4 . > "$LOGS/$1.log" 2>&1) &
  PIDS+=($!)
}
PIDS=()
start researcher researcher 8001 --a2a
start judge judge 8002 --a2a
start content_builder content_builder 8003 --a2a

export RESEARCHER_AGENT_CARD_URL=http://localhost:8001/a2a/agent/.well-known/agent-card.json
export JUDGE_AGENT_CARD_URL=http://localhost:8002/a2a/agent/.well-known/agent-card.json
export CONTENT_BUILDER_AGENT_CARD_URL=http://localhost:8003/a2a/agent/.well-known/agent-card.json
for u in $RESEARCHER_AGENT_CARD_URL $JUDGE_AGENT_CARD_URL $CONTENT_BUILDER_AGENT_CARD_URL; do
  for i in $(seq 60); do curl -sf "$u" >/dev/null && break; sleep 1; done
done
start orchestrator orchestrator 8004
for i in $(seq 60); do curl -sf localhost:8004/list-apps >/dev/null && break; sleep 1; done

(cd app && AGENT_SERVER_URL=http://localhost:8004 exec python3 -m uvicorn main:app --host 127.0.0.1 --port 8000 > "$LOGS/app.log" 2>&1) &
PIDS+=($!)
for i in $(seq 60); do curl -sf localhost:8000/ >/dev/null && break; sleep 1; done

echo "Researcher :8001  Judge :8002  Content builder :8003  Orchestrator :8004"
echo "Web app: http://localhost:8000   (model $GEMMA_MODEL at $GEMMA_API, logs in logs/)"
trap 'kill ${PIDS[*]} 2>/dev/null; exit' INT TERM
wait
