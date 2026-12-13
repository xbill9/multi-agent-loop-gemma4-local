# CLAUDE.md

Sibling of `~/multi-agent-loop` (the ADK 2.0 + A2A multi-agent codelab): the same four agents and web app, with every model call sent to Gemma 4 E2B (exact Q4_0 repack) served on the local GTX 1650 Ti by llama.cpp. Serving follows `~/adk-hello-world-gemma4-local`.

## Commands

`make check` (ruff + offline unit tests), `make serve [M=e4b]`, `make run`, `make smoke` (needs `make run` going; six topics through :8000, scored by code from the orchestrator session), `make stop`.

## Layout

- `shared/` holds `adk_app.py`, `a2a_utils.py`, `authenticated_httpx.py`, `gemma.py`, `otel_compat.py`. Agent directories symlink to them; edit the file in `shared/`. `agents/orchestrator/authenticated_httpx.py` is a separate copy.
- `shared/adk_app.py` imports `otel_compat` before `google.adk`; without it every agent dies at import with a `get_logger` TypeError on opentelemetry-api 1.46.
- The researcher's `search_first` callback is what makes it search; the instruction alone did not (2 of 6 topics skipped the tool).
- Ports: researcher 8001, judge 8002, content builder 8003, orchestrator 8004, web app 8000, llama-server 8080.

## Python

No virtualenvs; system `python3` (pyenv 3.14.x) and `pip install`. Keep pins `>=` the installed latest, never downgrade; patch breakages in code.
