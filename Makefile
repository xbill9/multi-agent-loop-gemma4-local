# The ADK 2.0 multi-agent codelab (researcher, judge, content builder, orchestrator over A2A)
# with every model call served by Gemma 4 on the local GPU through llama.cpp.

M ?= e2b

.PHONY: help install serve stop run smoke lint test check clean

help:
	@echo "make install        pip install the requirements (system python3, no venv)"
	@echo "make serve [M=e4b]  serve Gemma 4 E2B (default) or E4B on :8080 in the background"
	@echo "make stop           stop llama-server and the five services"
	@echo "make run            start the four agents and the web app (http://localhost:8000)"
	@echo "make smoke          with make run going: six course requests, scored by code"
	@echo "make lint | test | check"

install:
	python3 -m pip install -r requirements.txt

serve:
	mkdir -p logs
	$$(command -v setsid) nohup ./serve.sh $(M) > logs/server-$(M).log 2>&1 < /dev/null &
	@for i in $$(seq 120); do curl -sf localhost:8080/health >/dev/null && echo "gemma-4-$(M) up on :8080" && exit 0; sleep 1; done; echo "server not up, see logs/server-$(M).log"; exit 1

stop:
	-fuser -k 8000/tcp 8001/tcp 8002/tcp 8003/tcp 8004/tcp
	-pkill -x llama-server

run:
	GEMMA_MODEL=gemma-4-$(M) ./run_local.sh

smoke:
	python3 scripts/smoke.py "the history of the Erie Canal" "how vaccines train the immune system" \
	  "the basics of photosynthesis" "the French Revolution" "how TCP congestion control works" \
	  "the life cycle of stars"

lint:
	ruff check shared agents app scripts tests
	bash -n serve.sh run_local.sh

test:
	python3 -m compileall -q shared agents app scripts tests
	python3 -m unittest discover -s tests -v

check: lint test

clean:
	find . -name __pycache__ -type d -prune -exec rm -rf {} +
	rm -rf .ruff_cache
