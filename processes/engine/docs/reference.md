# Engine Development References

## 이 문서의 목적

Ollama, vLLM과 같은 추론 시스템을 만들기 위해 필요한 지식은 한 권의 책에 정리되어
있지 않다.

Infera Engine에는 여러 분야가 동시에 들어간다.

```text
Rust 시스템 프로그래밍
├── 프로세스와 IPC
├── 동시성과 Resource ownership
├── 모델과 Tensor Runtime
├── GPU와 Device Memory
├── Scheduler와 Backpressure
├── KV Cache
├── 분산 시스템
└── Production 관측성과 성능 분석
```

모든 자료를 먼저 읽고 개발을 시작하지 않는다. 현재 구현하는 컴포넌트에 필요한
부분만 읽고, PoC로 가정을 검증한 뒤 다음 단계로 이동한다.

## 핵심 도서

### Systems Performance, 2nd Edition

- 저자: Brendan Gregg
- 출판: Addison-Wesley, 2020
- [공식 도서 페이지](https://www.brendangregg.com/systems-performance-2nd-edition-book.html)

#### Infera에서 필요한 이유

Infera가 성능을 제품 차별점으로 삼으려면 단순한 초당 Token 수가 아니라 CPU,
Memory, Disk, Network, Queue와 Tail Latency를 함께 분석해야 한다.

이 책은 특정 ML Framework 사용법보다 다음 질문에 답하는 방법을 제공한다.

- 병목이 CPU 연산인지 Memory bandwidth인지 어떻게 확인하는가?
- 처리량은 늘었지만 Tail Latency가 악화됐는지 어떻게 판단하는가?
- Queue가 지연을 만들고 있는가?
- Benchmark 결과가 실제 Workload를 대표하는가?
- Capacity 한계와 Resource saturation을 어떻게 찾는가?

#### 연결되는 Engine 문서

- [d.planner.md](d.planner.md)
- [e.resource-manager.md](e.resource-manager.md)
- [f.local-scheduler.md](f.local-scheduler.md)
- [g.execution-state.md](g.execution-state.md)

#### 우선 읽을 부분

```text
2장  Methodology
5장  Applications
6장  CPUs
7장  Memory
12장 Benchmarking
```

처음부터 전체를 완독하지 않는다. 실제 성능 측정을 시작할 때 관측 도구와 Linux
세부 장을 추가로 참고한다.

---

### Rust Atomics and Locks

- 저자: Mara Bos
- 출판: O’Reilly, 2023
- [저자가 공개한 무료 웹북](https://mara.nl/atomics/)

#### Infera에서 필요한 이유

Engine에는 여러 종류의 동시 상태가 존재한다.

- Deployment 상태 전이
- Worker/Engine lifecycle
- 요청 Queue
- Cancellation
- Resource Reservation
- 공유 Cache Block
- Driver와 Device Context 접근

이 책은 Rust의 Thread, Mutex, Condition Variable, Atomic과 Memory ordering을
설명한다. Scheduler와 Resource Manager에서 잘못된 공유 상태를 만들지 않기 위해
필요하다.

#### 연결되는 Engine 문서

- [c.deployment-manager.md](c.deployment-manager.md)
- [e.resource-manager.md](e.resource-manager.md)
- [f.local-scheduler.md](f.local-scheduler.md)
- [g.execution-state.md](g.execution-state.md)

#### 읽는 순서

초기에는 다음 개념만 익힌다.

- Thread와 shared ownership
- Mutex와 RwLock
- Condition Variable
- Atomic의 목적
- OS synchronization primitive

Lock-free Queue와 직접 만든 Mutex는 초기 구현 범위가 아니다. Tokio Channel과
검증된 표준 동기화 도구를 우선 사용한다.

---

### Designing Data-Intensive Applications, 2nd Edition

- 저자: Martin Kleppmann, Chris Riccomini
- 출판: O’Reilly, 2026
- [O’Reilly 공식 페이지](https://www.oreilly.com/library/view/designing-data-intensive-applications/9781098119058/)

#### Infera에서 필요한 이유

Engine 단일 프로세스보다 Scheduler, Gateway, Cluster를 Production 환경으로 확장할
때 도움이 된다.

- Source of Truth와 Derived State 구분
- Encoding과 Protocol evolution
- 분산 시스템의 Timeout과 불확실성
- Replica와 Partition
- 장애 감지와 복구
- 일관성과 가용성의 Trade-off

#### 연결되는 영역

```text
processes/gateway
processes/scheduler
processes/cluster
processes/engine의 Remote Protocol
```

Engine 첫 PoC 전에 완독할 필요는 없다. Cluster membership, Replica placement와
Remote Engine을 구현하기 직전에 읽는다.

---

### Designing Machine Learning Systems

- 저자: Chip Huyen
- 출판: O’Reilly, 2022
- [O’Reilly 공식 페이지](https://www.oreilly.com/library/view/designing-machine-learning/9781098107956/)

#### Infera에서 필요한 이유

이 책은 추론 Kernel 구현서가 아니라 ML System 전체의 Reliability, Deployment와
Monitoring을 다룬다.

Infera에서는 다음 설계에 도움이 된다.

- Model과 Artifact version
- Deployment lifecycle
- Production readiness
- 여러 Workload를 지원하는 Platform
- Model monitoring
- 운영 지표와 실패 처리

#### 연결되는 Engine 문서

- [a.model-loading.md](a.model-loading.md)
- [c.deployment-manager.md](c.deployment-manager.md)
- [d.planner.md](d.planner.md)
- [i.engine-service.md](i.engine-service.md)

Model 학습과 Data Pipeline 부분보다 Serving, Deployment, Monitoring과 Platform
설계 부분을 우선한다.

---

### Programming Massively Parallel Processors, 4th Edition

- 저자: David B. Kirk, Wen-mei W. Hwu, Izzat El Hajj
- 출판: Morgan Kaufmann
- [공식 출판사 페이지](https://www.educate.elsevier.com/book/details/9780323912310)

#### Infera에서 필요한 이유

GPU의 Thread hierarchy, Memory hierarchy, 병렬 실행과 성능 특성을 체계적으로
이해하는 데 도움이 된다.

다음 단계에서 필요하다.

- Native CUDA Driver
- GPU Memory와 Buffer layout
- Kernel 성능 분석
- Host–Device transfer
- Occupancy와 Memory throughput
- Multi-GPU

#### 연결되는 Engine 문서

- [b.executor.md](b.executor.md)
- [e.resource-manager.md](e.resource-manager.md)
- [g.execution-state.md](g.execution-state.md)
- [h.driver-registry.md](h.driver-registry.md)

Fake Driver, CPU 또는 Metal 기반 첫 추론 전에는 읽지 않아도 된다. CUDA Driver와
자체 Kernel을 다루기 시작할 때 학습한다.

## 필수 논문과 공식 문서

### PagedAttention

- 논문: Efficient Memory Management for Large Language Model Serving with
  PagedAttention
- [arXiv](https://arxiv.org/abs/2309.06180)

#### Infera에서 필요한 이유

vLLM의 핵심인 PagedAttention과 KV Cache Block 관리의 배경을 설명한다.

집중해서 볼 질문:

- 요청별 연속 메모리 할당은 왜 낭비되는가?
- 논리 Block과 물리 Block을 왜 분리하는가?
- 마지막 Block 외의 단편화를 어떻게 줄이는가?
- Prefix와 Beam이 Block을 어떻게 공유하는가?
- KV Memory 효율이 Batch 크기와 처리량에 어떤 영향을 주는가?

#### 연결되는 Engine 문서

- [e.resource-manager.md](e.resource-manager.md)
- [f.local-scheduler.md](f.local-scheduler.md)
- [g.execution-state.md](g.execution-state.md)

첫 Loader와 Executor 구현에는 필요 없다. Continuous Batching과 KV Cache Block
Manager를 구현할 때 읽는다.

---

### NVIDIA CUDA Programming Guide

- [공식 가이드](https://docs.nvidia.com/cuda/cuda-programming-guide/index.html)

#### Infera에서 필요한 이유

CUDA는 빠르게 변경되므로 책만으로 최신 Runtime, Memory와 Graph 기능을 판단하지
않는다. NVIDIA 공식 가이드를 기준 자료로 사용한다.

#### 처음 읽을 부분

```text
Programming Model
Thread Hierarchy
Memory Hierarchy
Heterogeneous Programming
기본 Performance Guidelines
```

#### 이후 참고할 부분

```text
Asynchronous execution
CUDA Graphs
Unified Memory
Multi-GPU
Memory model
```

#### 연결되는 Engine 문서

- [b.executor.md](b.executor.md)
- [e.resource-manager.md](e.resource-manager.md)
- [g.execution-state.md](g.execution-state.md)
- [h.driver-registry.md](h.driver-registry.md)

---

### vLLM

- [Architecture Overview](https://docs.vllm.ai/en/latest/design/arch_overview/)
- [Engine Core API](https://docs.vllm.ai/en/stable/api/vllm/v1/engine/core/)
- [GPU Model Runner](https://docs.vllm.ai/en/stable/api/vllm/v1/worker/gpu/model_runner/)

#### 읽는 방법

Repository 전체를 처음부터 읽지 않는다. 현재 만드는 Infera 컴포넌트와 대응되는
부분만 추적한다.

```text
Model Loading
  → model loader / model runner의 load_model

Executor
  → worker / model runner

Local Scheduler
  → EngineCore scheduler

KV Cache
  → KV cache manager / block pool

Distributed execution
  → executor / worker / distributed
```

#### 주의

vLLM의 구조를 그대로 복제하지 않는다. vLLM은 LLM Serving에 최적화되어 있지만
Infera는 Embedding, Reranking, Vision, Speech와 Diffusion도 지원해야 한다.

---

### Ollama

- [FAQ: Model Load, Keep-alive와 Unload](https://docs.ollama.com/faq)
- [Generate API](https://docs.ollama.com/api/generate)
- [Modelfile](https://docs.ollama.com/modelfile)

#### Infera에서 배울 부분

- 첫 요청에서 자동 Load
- Keep-alive
- 명시적 Unload
- 로컬 모델 실행 경험
- 단순한 모델 이름과 설정

#### 그대로 가져오지 않을 부분

- 모델 종류를 LLM 중심으로 제한
- Load 과정과 실행 계획을 사용자에게 숨김
- Production Cluster의 Control Plane 부재

## 개발 단계별 학습 경로

### Stage 1 — Engine Process Boundary

개발 대상:

- Engine 실행
- IPC Handshake
- Health
- Shutdown
- Crash와 Timeout 감지

필요한 학습:

- Tokio Process
- Unix Domain Socket
- Length-prefix framing
- Rust ownership과 error handling

GPU와 ML 지식은 필요 없다.

관련 문서:

- [i.engine-service.md](i.engine-service.md)

### Stage 2 — Deployment Manager

개발 대상:

- 상태 전이
- Timeout
- Cancellation
- Rollback
- Idempotency

필요한 학습:

- 상태 머신
- RAII
- Tokio cancellation
- Idempotent operation

관련 문서:

- [c.deployment-manager.md](c.deployment-manager.md)

### Stage 3 — Fake Loader와 Executor

개발 대상:

- Fake ModelSpec
- Fake LoadedModel
- Warmup
- Streaming
- Cancel
- Unload

필요한 학습:

- Trait과 ownership
- Async stream
- Resource cleanup
- Backpressure

관련 문서:

- [a.model-loading.md](a.model-loading.md)
- [b.executor.md](b.executor.md)
- [h.driver-registry.md](h.driver-registry.md)

### Stage 4 — llama.cpp Driver

개발 대상:

- GGUF Load
- CPU 또는 Metal 실행
- Token Streaming
- 실제 Memory 측정

필요한 학습:

- Transformer Prefill과 Decode
- Tokenizer
- GGUF
- llama.cpp API
- Rust FFI와 `unsafe`

관련 문서:

- [a.model-loading.md](a.model-loading.md)
- [b.executor.md](b.executor.md)
- [e.resource-manager.md](e.resource-manager.md)

### Stage 5 — Scheduler와 Execution State

개발 대상:

- Concurrent request
- Continuous/Dynamic Batching
- KV Cache Block
- Admission과 Backpressure

필요한 학습:

- PagedAttention
- Queueing과 Fairness
- KV Cache Memory 계산
- Cancellation과 Preemption

관련 문서:

- [f.local-scheduler.md](f.local-scheduler.md)
- [g.execution-state.md](g.execution-state.md)

### Stage 6 — CUDA와 Production

개발 대상:

- CUDA Driver
- 성능 최적화
- 다중 Engine
- Remote Transport
- Production 운영

필요한 학습:

- CUDA Programming Model
- GPU Memory와 Profiling
- Systems Performance
- Distributed systems

관련 문서:

- [d.planner.md](d.planner.md)
- [e.resource-manager.md](e.resource-manager.md)
- [h.driver-registry.md](h.driver-registry.md)
- [i.engine-service.md](i.engine-service.md)

## 권장 우선순위

### 지금 바로 읽기

1. Rust Atomics and Locks에서 Thread, Mutex와 기본 동시성
2. Tokio Process와 Unix Socket 공식 문서
3. vLLM Architecture Overview

### 실제 모델 Load를 시작할 때

1. Ollama Load/Keep-alive 동작
2. vLLM Model Runner의 `load_model`
3. llama.cpp API와 GGUF

### Scheduler와 KV Cache를 시작할 때

1. PagedAttention
2. Systems Performance의 Memory와 Benchmarking
3. vLLM Scheduler/KV Cache 코드

### CUDA를 시작할 때

1. Programming Massively Parallel Processors
2. NVIDIA CUDA Programming Guide
3. Nsight Systems/Compute 공식 문서

## 학습 원칙

1. 책을 완독한 뒤 구현하려 하지 않는다.
2. 현재 컴포넌트에 필요한 장만 읽는다.
3. 읽은 개념은 Fake Driver 또는 작은 PoC로 검증한다.
4. 성능 주장은 Benchmark와 Profile로 검증한다.
5. 특정 경쟁 제품의 구조를 그대로 복제하지 않는다.
6. LLM 전용 개념을 범용 Model Runtime 전체에 강제하지 않는다.
7. 기술 선택과 학습 결과를 해당 컴포넌트 문서에 다시 기록한다.

