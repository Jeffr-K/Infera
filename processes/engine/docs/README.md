# Engine Documents

Engine은 Infera에서 모델을 실행 가능한 상태로 만들고 요청을 수행하는 Data Plane
프로세스다.

핵심 역할은 다음 두 단계로 나뉜다.

```text
Model Deployment lifecycle
  Load → Warmup → Ready → Drain → Unload

Request execution lifecycle
  Admit → Batch/Plan → Execute → Stream/Complete → Release
```

초기 구현은 Model Deployment lifecycle부터 시작한다. 모델을 안정적으로 Load하고
Ready 상태를 판별하지 못하면 Scheduler, KV Cache와 고성능 Batching을 구현해도
신뢰할 수 있는 Serving System이 되지 않는다.

## 문서

1. [a.model-loading.md](a.model-loading.md) — 모델 Load의 의미, 단계, 상태와 완료 기준
2. [b.executor.md](b.executor.md) — Loaded Model의 Warmup과 실제 요청 실행
3. [c.deployment-manager.md](c.deployment-manager.md) — 전체 Deployment 상태와 Rollback
4. [d.planner.md](d.planner.md) — Driver, Device, Memory 실행 계획
5. [e.resource-manager.md](e.resource-manager.md) — Device와 Memory 예약 및 사용량
6. [f.local-scheduler.md](f.local-scheduler.md) — Engine 내부 Admission과 Batch 구성
7. [g.execution-state.md](g.execution-state.md) — KV Cache 등 Workload별 실행 상태
8. [h.driver-registry.md](h.driver-registry.md) — Native, Bridge, Remote Driver 등록
9. [i.engine-service.md](i.engine-service.md) — Wire Protocol과 프로세스 통신 경계

보조 자료:

- [reference.md](reference.md) — Engine 개발 단계별 도서, 논문과 공식 문서

## 개발 순서

각 문서는 독립 구현 단위지만 앞 문서의 계약을 선행 조건으로 사용한다.

```text
a. Model Loading
  → b. Executor
  → c. Deployment Manager
  → d. Planner
  → e. Resource Manager
  → f. Local Scheduler
  → g. Execution State
  → h. Driver Registry
  → i. Engine Service
```

첫 구현에서는 실제 GPU와 모델 대신 Fake Driver와 고정 Hardware Snapshot을 사용한다.
모든 상태 전이와 실패 정리가 검증된 뒤 llama.cpp Driver를 연결한다.

## 용어

- **Artifact**: GGUF, Safetensors, Tokenizer, Adapter 등 저장된 파일
- **ModelSpec**: 모델의 정체성, Capability, Artifact와 실행 요구사항
- **Deployment**: 특정 ModelSpec을 특정 실행 정책으로 제공하려는 선언
- **Driver**: llama.cpp, ONNX Runtime, vLLM 등 실제 실행 구현과의 Adapter
- **Resident Model**: Weight와 Runtime 상태가 Device에 준비된 모델
- **Engine**: Deployment를 Resident 상태로 만들고 요청을 실행하는 프로세스
