# Multi-Agent System with ADK 2.0 and A2A, Local Gemma 4 Edition

The four agents of [multi-agent-loop](https://github.com/xbill9/multi-agent-loop) (the ADK 2.0 and A2A codelab: researcher, judge, content builder and an orchestrator that loops research and judging, then builds a course), with every model call served by Gemma 4 E2B on a 4 GB laptop GPU instead of Gemini. llama.cpp serves the model with an OpenAI-compatible API, and ADK reaches it through LiteLLM. No Google Cloud project and no API key.

Measured on a GTX 1650 Ti Max-Q (4 GB), llama.cpp `7182ef7`, google-adk 2.16.0, a2a-sdk 1.4.1, LiteLLM 1.113.3, Python 3.14.7, 2026-12-13.

---

#### Findings

**All six test topics produce a course end to end, in 41 to 55 seconds each** (`make smoke`): the researcher searched Wikipedia, the judge returned valid JSON with `status: pass`, the loop ended after one round, and the course has an H1 title and 4 or 5 H2 sections. Card memory with the model and drafter loaded: 1,763 MiB of 4,096.

**Without a forced first search, E2B often skips the tool.** Told in its instructions to always call `search_wikipedia` first, the researcher still answered from its own knowledge for 2 of 6 topics. A `before_model_callback` that sets the tool mode to `ANY` whenever the latest turn is a request rather than a tool result brings it to 6 of 6.

**The judge passed every first round in these runs.** Course text comes from a 2B-effective model and Wikipedia introductions; check facts before using one.

**A second research round doubles what the content builder reads; sending it the final research plus each round's feedback halves it again and keeps the specifics.** ADK's `RemoteA2aAgent` forwards the whole orchestrator session to the builder: every research draft and every verdict. `scripts/builder_context.sh` forces a failed first verdict (`JUDGE_FAIL_FIRST=1`) and compares the builder's prompt with the full session against two `context_builder` functions: `BUILDER_CONTEXT=final` sends the request, the last research and a one-line verdict; `BUILDER_CONTEXT=final_feedback` adds every round's verdict and feedback text, one line each. Six topics, two repeats each, prompt tokens as LiteLLM reports them:

| Setup | Builder prompt tokens, median (range) | Seconds per run, median | Numbers in course, median |
| :--- | ---: | ---: | ---: |
| One round, full session | 1,609 (1,318–2,131) | 45.0 | 16 |
| Two rounds, full session | 3,105 (2,722–4,594) | 74.2 | 30 |
| Two rounds, final research only | 1,343 (416–1,614) | 70.3 | 17 |
| Two rounds, final research + each round's feedback | 1,606 (1,288–1,965) | 74.1 | 25 |

Final-only sent fewer tokens in 12 of 12 paired runs (median 1,888 fewer). Its courses carry fewer numbers in 10 of 12 pairs, at the one-round level: the forced feedback asks for "dates, key people, and figures with numbers", and with the full session the builder reads that critique and writes it in. Adding the feedback lines restores most of them: against the full session, final + feedback sent fewer tokens in 12 of 12 pairs (median 1,518 fewer) and, over the 8 pairs where both took exactly two rounds, had more numbers in 4 and fewer in 4 (median 2.5 fewer). When the judge still fails after the third round, final-only hands the builder only the last rejected draft (416 and 427 tokens in two runs). Every course in all three setups has an H1 title and H2 sections. Raw rows, courses included: `results/builder-context.jsonl`; summary: `python3 scripts/builder_report.py`.

---

#### Run It

You need an NVIDIA GPU with 4 GB, llama.cpp built with CUDA, and the Gemma 4 E2B exact Q4_0 repack with its QAT drafter:

| Role | Hugging Face repo | File | SHA-256 |
| :--- | :--- | :--- | :--- |
| E2B model | [xbill9/gemma-4-E2B-it-qat-q4_0-exact-gguf](https://huggingface.co/xbill9/gemma-4-E2B-it-qat-q4_0-exact-gguf) | `gemma-4-E2B-it-q4_0-exact.gguf` | `419db9a6bf3bc15d770c85ccf9216827aa88c64fe8f3d72fbe5674f48efe2dc8` |
| E2B drafter | [xbill9/gemma-4-E2B-it-qat-assistant-q4_0-exact-gguf](https://huggingface.co/xbill9/gemma-4-E2B-it-qat-assistant-q4_0-exact-gguf) | `gemma-4-E2B-it-qat-assistant-q4_0-exact.gguf` | `060f5a0158f8120d25137866b90e04e21cd0d2d23de1db7a9cc3b7f00e60bd11` |

`serve.sh` is the one from [adk-hello-world-gemma4-local](https://github.com/xbill9/adk-hello-world-gemma4-local) and reads model paths from the [gemma4-dev](https://github.com/xbill9/gemma4-dev) 1650 Ti rigs' `tpu.env`; point it at your own files if you keep them elsewhere. `make serve M=e4b` serves E4B instead (not measured here).

```bash
make install    # requirements into the system python3, no venv
make serve      # Gemma 4 E2B on :8080
make run        # researcher :8001, judge :8002, content builder :8003, orchestrator :8004, web app :8000
make smoke      # in a second terminal: six course requests through the web app, scored by code
```

Open http://localhost:8000 and ask for a course. Service logs are in `logs/`.

---

#### What Changed From the Codelab

- **`shared/gemma.py`** builds the model every LLM agent uses: a LiteLLM model `openai/gemma-4-e2b` at `http://127.0.0.1:8080/v1` (`GEMMA_MODEL`, `GEMMA_API`), which asks again, up to twice, when a turn has no text and no tool call (`GEMMA_RETRY_EMPTY=0` turns that off). It is symlinked into `agents/researcher`, `agents/judge` and `agents/content_builder`, whose `MODEL = "gemini-3-flash-preview"` became `gemma_model()`.
- **Researcher**: `google_search` is a Gemini built-in tool, so it searches Wikipedia instead with `search_wikipedia(query)`, a plain function tool that returns the introductions of the top three English Wikipedia articles. `search_first` forces a tool call on each new request.
- **Judge**: unchanged apart from the model. Its `output_schema` reaches llama.cpp as a JSON schema response format.
- **Content builder, orchestrator**: unchanged apart from the model. The orchestrator calls no model.
- **`authenticated_httpx.py`** returns a plain client for `localhost` URLs, so no `gcloud` identity token is needed. The web app exports Cloud Trace spans only when `GOOGLE_CLOUD_PROJECT` is set.
- **`shared/otel_compat.py`** patches `opentelemetry-api` 1.46's renamed `get_logger` keywords, which google-adk 2.16.0 still passes at import time.
- Dockerfiles, `uv.lock` files and the Cloud Run deploy are left out: this edition runs on one machine.

---

#### License

Apache 2.0. The agents and web app come from [GoogleCloudPlatform/devrel-demos](https://github.com/GoogleCloudPlatform/devrel-demos) (`agents/build-with-ai/production-ready-ai/`) by way of multi-agent-loop.
