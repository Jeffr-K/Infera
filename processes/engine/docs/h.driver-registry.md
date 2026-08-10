# Driver Registry

## 목적

Driver Registry는 Engine이 사용할 수 있는 Driver와 Capability를 등록하고 Planner와
Deployment Manager에 안전한 Factory를 제공한다.

## 선행 문서

- [d.planner.md](d.planner.md)
- [g.execution-state.md](g.execution-state.md)

## Driver 범위

```text
Native
├── llama.cpp
├── Candle
├── ONNX Runtime
└── TensorRT

Bridge
├── vLLM
├── Triton
└── Ollama

Remote
└── OpenAI-compatible/Custom
```

## 책임

- Driver 등록과 식별
- Version과 ABI/Protocol 정보
- Capability Snapshot
- Model Format와 Workload 호환성
- Planner 후보 제공
- Loader/Executor Factory
- Driver Health
- 안전한 초기화와 Shutdown

## 비책임

- 최종 Driver 선택 정책
- Model Deployment 상태
- 사용자 요청 Routing
- Artifact Registry

## Capability

```text
DriverDescription
├── id/version
├── workloads
├── model_formats
├── architectures
├── devices
├── precisions
├── batching
├── streaming
├── cancellation
├── execution_state
└── parallelism
```

Capability 선언과 실제 Warmup 결과가 다르면 Driver를 Ready로 사용하지 않는다.

## Plugin 정책

초기에는 Compile-time 등록을 사용한다. Dynamic Library Plugin은 ABI, 서명,
Crash isolation과 Supply-chain 위험을 별도로 해결한 뒤 도입한다.

외부 Server 연동은 Dynamic Library보다 Bridge Driver로 우선 지원한다.

## 구현 단계

1. Static Registry
2. Fake Driver
3. Capability 조회
4. Loader/Executor Factory
5. llama.cpp Driver
6. Remote/Bridge Driver
7. Driver Health와 Quarantine

## 완료 기준

- [ ] 중복 Driver ID를 거부한다.
- [ ] Planner가 Capability로 후보를 필터링할 수 있다.
- [ ] Driver 생성 실패가 Engine 전체 Panic이 되지 않는다.
- [ ] Driver Version이 Plan과 관측 정보에 포함된다.
- [ ] Fake Driver로 전체 Load/Execute 흐름을 검증한다.
- [ ] 지원하지 않는 기능을 조용히 무시하지 않는다.

