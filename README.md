# Infera

An open-model inference runtime. Ollama-like simplicity on the outside, vLLM-like architecture on the inside.

- **OpenAI-compatible API** — `/v1/chat/completions`, `/v1/completions`
- **Native management API** — pull, list, show, remove models
- **Content-addressed model store** — GGUF and Safetensors, verified by SHA-256
- **Multi-backend execution** — CPU, Apple Silicon (Metal), NVIDIA (CUDA)
- **Continuous batching** — concurrent requests share GPU memory efficiently
- **Worker process isolation** — a crashed worker does not kill the API server

> **Status:** Phase 0 — workspace scaffolding. Not ready for use.

## Quick Start

```sh
# build
cargo build --release

# run a model (Phase 1+)
infera run llama3.2
```

## Development

Requires Rust 1.85+ (edition 2024).

```sh
just ci        # fmt + clippy + test + deny (full CI suite)
just build     # build all crates
just test      # run all tests
just lint      # clippy --all-targets
just fmt       # cargo fmt --all
```

## Architecture

Two processes communicate over a Unix socket:

| Process | Responsibility |
|---|---|
| `infera` | HTTP server, CLI, auth, tokenizer, scheduler, model registry, worker supervisor |
| `infera-worker` | One model instance, KV cache ownership, prefill/decode execution |

See [`docs/a.architecture/`](docs/a.architecture/) for detailed design documents.

### Crate Layout

```
crates/
  infera-core       shared error types, config, constants
  infera-model      model manifest, ModelSpec, chat templates
  infera-protocol   IPC message types (frontend ↔ worker)
  infera-observe    tracing and metrics initialisation
  infera-backend    InferenceBackend trait
  infera-llamacpp   GGUF backend via llama.cpp
  infera-engine     request scheduler, sequence state machine, KV cache manager
  infera-control    model registry, artifact puller, worker supervisor
  infera-server     HTTP/SSE server, OpenAI API, auth
  infera-worker     worker process binary
  infera-cli        user-facing CLI binary
```

## License

Apache-2.0 — see [LICENSE](LICENSE).
