# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Status

Infera is a **greenfield Rust project** currently in Phase 0 (Workspace Foundation). The workspace is scaffolded with all 11 crates; all are stubs. Design documents are in `docs/a.architecture/`.

## Commands

```bash
cargo build          # compile
cargo test           # run all tests
cargo test <name>    # run a single test by name
cargo clippy         # lint
cargo fmt            # format
```

The workspace will eventually be split into crates under `crates/`. Until then, all code lives under `src/`.

## Architecture

Infera is an open-model inference runtime — Ollama-like simplicity with vLLM-like internal architecture. Full design docs live in `docs/a.architecture/`.

### Two-Process Model

**Frontend (`infera` process):**
- HTTP server (port 11435, OpenAI-compatible `/v1/*` + native `/api/*`)
- CLI, auth, rate limiting, chat template application
- Tokenizer pool, request scheduler
- Model registry and artifact downloader
- Worker process supervisor (creates/terminates/monitors workers)

**Worker (`infera-worker` process):**
- Owns one model instance + one or more device groups
- Loads model weights, owns KV cache memory
- Executes prefill and decode batches
- Isolated from frontend — worker death doesn't kill the API server

### Request Flow

```
Client → API Server (auth, validation, template)
       → Tokenizer → Scheduler
       → KV Cache block reservation
       → Model Worker (GGUF/Safetensors)
       → Device (CPU / Metal / CUDA)
       → Token stream back via SSE
```

### Planned Crate Layout

```
crates/
  infera-cli/        # user-facing CLI
  infera-server/     # HTTP/SSE, auth, API DTOs
  infera-control/    # registry, artifact puller, worker supervisor
  infera-engine/     # scheduler, sequence state machine, KV policies
  infera-worker/     # worker process and execution loop
  infera-backend/    # InferenceBackend trait
  infera-llamacpp/   # GGUF adapter (llama.cpp FFI)
  infera-model/      # manifest format, ModelSpec, chat templates
  infera-protocol/   # internal IPC messages (Unix socket + MessagePack)
  infera-observe/    # tracing, metrics, opentelemetry
```

### Key Abstractions

**`InferenceBackend` trait** — all execution backends implement this:
```rust
async fn load(spec: &ModelSpec, devices: &DevicePlan) -> Result<Self>;
fn capabilities(&self) -> BackendCapabilities;
async fn execute(&mut self, batch: ExecutionBatch) -> Result<ExecutionOutput>;
async fn unload(self) -> Result<()>;
```

**`Sequence`** — one generation request, with state machine: `Waiting → Prefill → Decode → Finished | Cancelled`

**Model Manifest** — content-addressed JSON (SHA-256 digest) stored at `~/.infera/models/manifests/<name>/<tag>.json`, with blobs under `~/.infera/models/blobs/sha256-<digest>`.

**Model state machine:** `Absent → Pulling → Available → Loading → Ready → Draining → Available`

### Design Constraints

- API layer never calls tensor runtimes directly — always goes through the worker process boundary
- No thread or process per request; queues have explicit size and memory budgets
- Cancellation, timeouts, and backpressure are treated as normal flow, not errors
- Config priority: CLI flags > env vars > `config.toml` > safe defaults
- IPC between frontend and worker: Unix socket with length-delimited MessagePack/Protobuf

### Technology Candidates (not yet locked in)

| Concern | Candidate |
|---|---|
| HTTP | axum + hyper + tower |
| Async | tokio |
| CLI | clap |
| Serialization | serde, serde_json |
| GGUF backend | llama-cpp-2 or thin llama.cpp FFI |
| Native tensors | candle |
| Config | figment + toml |
| Observability | tracing, metrics, opentelemetry |
