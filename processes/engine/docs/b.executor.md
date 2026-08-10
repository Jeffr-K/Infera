# Executor

## 결론

Loader가 모델을 메모리와 Runtime에 Materialize하면 Executor가 이를 사용해 실제
요청을 실행한다.

```text
Deployment Manager
  ├── Loader
  │     ModelSpec + LoadPlan
  │       → LoadedModel
  │
  └── Executor
        LoadedModel + ExecutionPlan
          → initialize
          → warmup
          → execute
          → cancel
          → shutdown
```

Loader의 성공은 `Loaded`를 의미한다. Executor 초기화와 Warmup까지 성공하고
Deployment Manager가 Health와 Memory 조건을 확인해야 최종 `Ready`가 된다.

```text
Loading
  → Loaded
  → InitializingExecutor
  → Warming
  → Ready
```

## 왜 분리하는가

Load와 Execute는 성격이 다르다.

| 구분 | Loader | Executor |
|---|---|---|
| 호출 빈도 | Deployment당 드물게 | 요청과 Step마다 반복 |
| 실행 경로 | Control Path | Hot Data Path |
| 주요 I/O | Disk, Network Store, Host Memory | Device Memory, Kernel, Remote RPC |
| 주요 결과 | LoadedModel | Output Chunk/Result |
| 실패 영향 | Deployment가 Ready되지 않음 | 개별 요청 또는 Engine 상태에 영향 |
| 최적화 기준 | Load 시간과 Peak Memory | Latency, Throughput, Batch 효율 |

두 역할을 하나의 큰 객체에 넣으면 Load 관련 Lock, 파일 처리, Manifest 해석이 요청
Hot Path로 새어 들어가기 쉽다.

## 책임 경계

### Deployment Manager

전체 상태 전이를 조율한다.

- ModelSpec과 DeploymentSpec 수신
- LoadPlan 승인
- Loader 호출
- Executor 생성과 Warmup 지시
- Ready 공개
- Drain과 Unload 순서 제어
- 실패 시 Rollback과 Resource cleanup

### Loader

모델을 실행 Runtime에 올린다.

- Artifact 열기와 최종 검증
- Weight mapping 또는 Device 복사
- Tensor layout와 Quantization 적용
- Adapter 결합
- Driver Runtime Handle 생성
- Load 단계 Memory 측정

Loader는 신규 사용자 요청을 받지 않는다.

### Executor

LoadedModel을 사용해 요청을 실행한다.

- Warmup
- 입력을 Driver 실행 형식으로 변환
- Batch 또는 Job 실행
- Streaming/Step 출력
- Cancellation과 Deadline 반영
- 실행 상태와 Cache 관리
- 사용량과 성능 정보 반환
- Drain과 Shutdown

### Scheduler

어떤 요청을 언제 함께 실행할지 결정한다.

- Admission
- 우선순위와 Fairness
- Batch/Job 구성
- Memory와 Workload Budget
- Prefill/Decode 또는 Step 선택

Executor는 Scheduler 정책을 소유하지 않는다. Scheduler가 만든 실행 단위를 정확히
수행하고 결과와 Resource 사용량을 반환한다.

### Driver

실제 Runtime과 Device 차이를 흡수한다.

- llama.cpp Context
- ONNX Session
- TensorRT Engine
- vLLM Client
- Triton Client
- Native Device Kernel

Executor는 Driver 위에서 공통 실행 생명주기를 제공한다. Driver별 Fast Path를
사용할 수 있어야 하지만 Driver 내부 타입을 Engine 외부에 노출하지 않는다.

## LoadedModel

Loader가 반환하는 값은 실행 준비의 중간 산출물이다.

개념적으로 다음 정보를 가진다.

```text
LoadedModel
├── deployment_id
├── model_revision
├── driver_identity
├── driver_model_handle
├── device_allocation
├── resolved_capabilities
├── weight_memory
├── runtime_requirements
└── cleanup_guard
```

`driver_model_handle`은 Engine 내부에서만 사용하는 Opaque Handle이다.

LoadedModel은 다음을 보장한다.

- Artifact와 Model revision이 검증되었다.
- Weight와 필수 Runtime Resource가 생성되었다.
- Driver가 Handle의 소유권을 가진다.
- 실패 또는 Drop 시 정리 경로가 존재한다.

다음은 아직 보장하지 않는다.

- 대표 입력의 실행 성공
- 요청을 받을 수 있는 Readiness
- Peak Runtime Memory가 Budget 안에 있음
- Streaming과 Cancellation 동작

이 보장은 Executor Warmup에서 확인한다.

## Executor 초기화

Executor는 LoadedModel과 Workload별 ExecutionPlan으로 생성한다.

```text
ExecutorConfig
├── workload
├── batching limits
├── memory budget
├── cache policy
├── timeout policy
├── output policy
└── driver options
```

초기화 단계:

1. LoadedModel Handle 연결
2. Workload Capability 확인
3. 실행 Queue와 Buffer 생성
4. Cache 또는 Model-specific state 생성
5. Output 변환기 준비
6. Warmup Fixture 선택

## Warmup은 Executor 책임인가

Warmup 실행 자체는 Executor의 책임이다. Ready 전환 결정은 Deployment Manager의
책임이다.

```text
Deployment Manager
  → executor.warmup(plan)
  ← WarmupReport
  → Memory/Capability/Health 확인
  → Ready
```

Warmup에서 확인할 항목:

- 최소 대표 입력이 실행되는가?
- 출력 Shape와 dtype이 예상과 같은가?
- Lazy Kernel/JIT/Graph 초기화가 완료되는가?
- Runtime Peak Memory가 Budget 이내인가?
- Driver가 선언한 Capability가 실제로 동작하는가?
- 필요한 경우 Streaming 첫 Chunk를 생성할 수 있는가?

Warmup은 실제 사용자 요청으로 실행하지 않는다.

## 범용 실행 단위

Infera는 모든 실행을 Token 생성으로 표현하지 않는다.

```text
ExecutionWork
├── Generate
├── Embed
├── Rerank
├── Classify
├── Vision
├── Diffuse
├── Transcribe
├── Synthesize
└── DriverDefined
```

각 Workload는 다른 실행 단위를 가진다.

| Workload | 실행 단위 |
|---|---|
| Generate | Prefill/Decode Batch |
| Embed | Tensor Batch |
| Rerank | Query–Document Pair Batch |
| Vision | Image/Tensor Batch |
| Diffuse | Step Job |
| Transcribe | Audio Chunk/Segment |
| Remote Driver | RPC Request/Stream |

공통 Envelope와 상태 모델은 공유하되 Payload와 Scheduler 정책은 Workload별로
확장한다.

## 실행 흐름

```text
1. Scheduler가 ExecutionWork를 전달한다.
2. Executor가 Deployment 상태와 Deadline을 확인한다.
3. 공통 입력을 Driver 입력으로 변환한다.
4. 필요한 실행 상태를 예약한다.
5. Driver가 Batch, Step 또는 Remote Call을 수행한다.
6. Executor가 Driver 출력을 공통 결과로 변환한다.
7. Chunk 또는 완료 결과를 반환한다.
8. 사용량과 실행 상태를 갱신한다.
9. 완료/취소된 Resource를 해제한다.
```

## 실행 결과

```text
ExecutionOutput
├── request_id
├── deployment_id
├── kind
├── payload
├── usage
├── timing
├── finish_reason
└── driver_metadata
```

`payload`는 Token에 한정하지 않는다. Embedding Vector, Ranking Score, Image,
Transcript 또는 Driver-defined 결과가 될 수 있다.

Driver metadata는 Debug와 관측에 필요한 제한된 정보만 노출한다. 내부 Pointer,
Credential과 거대한 Tensor를 그대로 상위 프로세스로 전달하지 않는다.

## Streaming과 Step 실행

Executor는 두 실행 형태를 지원할 수 있어야 한다.

### Request/Response

```text
execute(work)
  → final output
```

Embedding, Reranking과 일반 분류에 적합하다.

### Streaming/Step

```text
start(work)
  → step(batch)
  → output chunk
  → step(batch)
  → output chunk
  → complete
```

Text Generation, Speech와 일부 Diffusion Preview에 적합하다.

Driver가 Step 제어를 노출하지 않는 경우 Executor는 Driver Stream을 공통
OutputChunk로 변환한다.

## Cancellation

Cancellation은 정상적인 실행 흐름이다.

```text
Queued
  → Queue에서 제거

Running
  → Driver cancel 요청
  → 현재 안전 지점까지 실행
  → 실행 상태 회수

Remote
  → Remote cancel 전파
  → 결과 폐기 여부 결정
```

Driver가 실행 중 취소를 지원하지 않으면 Capability에 명시하고 Executor는 결과를
폐기하되 Resource가 회수될 때까지 실제 사용량을 추적한다.

## Executor 상태

```text
Created
  → Warming
  → Ready
  → Draining
  → Stopped

Created/Warming/Ready/Draining
  → Failed
```

Deployment 상태와 Executor 상태는 연결되지만 동일하지 않다. 하나의 Deployment가
여러 Executor 또는 Device Rank를 가질 가능성을 열어 둔다.

## 동시성과 소유권

- LoadedModel Handle의 최종 소유자는 Executor 또는 Driver Runtime이다.
- 하나의 요청이 실행 상태를 단독으로 소유한다.
- 공유 Cache Block은 참조 수로 관리한다.
- Executor의 Device Context 접근은 명시된 실행 Thread/Task로 제한한다.
- Load/Unload와 Execute가 동시에 Resource를 변경하지 않도록 Deployment Lock을 둔다.
- Drain 이후에는 신규 Work를 받지 않는다.

전역 Mutex 하나로 전체 실행을 직렬화하지 않는다. Driver가 요구하는 Thread
affinity와 Device serialization을 명시적으로 모델링한다.

## Memory 책임

Executor가 추적하는 Memory:

- Runtime Workspace
- Input/Output Buffer
- KV Cache 또는 Model-specific state
- Batch Metadata
- Graph/JIT Runtime Memory
- Temporary execution allocation

Loader가 측정한 Weight Memory와 Executor의 Runtime Memory를 분리해 보고한다.

```text
resident_memory
  = weight_memory
  + executor_memory
  + cache_memory
  + driver_overhead
```

## 오류 분류

| 오류 | 의미 |
|---|---|
| executor_not_ready | Warmup 또는 초기화가 완료되지 않음 |
| unsupported_workload | Executor가 Workload를 지원하지 않음 |
| invalid_input | 공통 입력 검증 실패 |
| admission_rejected | Queue/Memory Budget 초과 |
| execution_timeout | Deadline 초과 |
| execution_cancelled | 사용자 또는 Scheduler가 취소 |
| driver_execution_failed | Driver 내부 실행 실패 |
| device_lost | GPU/Accelerator Context 손실 |
| output_conversion_failed | Driver 결과 변환 실패 |
| executor_draining | 신규 요청을 받지 않는 상태 |

Driver 오류 원문을 그대로 외부 API에 노출하지 않고 안정적인 Infera 오류로
정규화한다.

## 관측 지표

- Executor 상태
- Workload별 요청 수
- Queue wait
- Batch/Job 크기
- 실행 시간
- Streaming first output latency
- Workload throughput
- 취소 반응 시간
- Device와 Runtime Memory
- Cache 사용률
- Driver 호출 시간과 오류
- Warmup 결과와 Peak Memory

## Loader와 Executor를 Driver에 어떻게 연결할 것인가

초기에는 Driver가 두 Factory를 제공하는 형태가 단순하다.

```text
Driver
  ├── plan(model, device) → LoadPlan
  ├── load(load_plan) → LoadedModel
  └── create_executor(loaded_model, execution_plan) → Executor
```

Remote Driver도 같은 의미를 유지한다.

```text
Remote load
  → endpoint와 remote deployment 확보

Remote executor
  → request/stream/cancel RPC 수행
```

향후 Loader와 Executor 구현을 별도 crate로 분리하더라도 Engine의 상태 계약은
유지한다.

## 첫 PoC 범위

Fake Driver로 다음 흐름을 검증한다.

```text
Fake Loader
  → LoadedModel
  → Fake Executor
  → WarmupReport
  → Ready
  → Execute
  → Output
  → Cancel
  → Drain
  → Shutdown
```

완료 기준:

- [ ] Loader 성공만으로 Ready가 되지 않는다.
- [ ] Warmup 성공 후에만 요청을 받는다.
- [ ] Warmup 실패 시 LoadedModel이 정리된다.
- [ ] Request/Response 실행이 동작한다.
- [ ] Streaming Fixture가 여러 OutputChunk를 반환한다.
- [ ] Queue 상태의 요청을 취소할 수 있다.
- [ ] 실행 중 취소가 Driver까지 전달된다.
- [ ] Drain 이후 신규 실행을 거부한다.
- [ ] Shutdown 후 LoadedModel Resource가 해제된다.
- [ ] GPU와 실제 모델 없이 통합 테스트가 가능하다.

## 다음 단계

Executor 다음에는 Scheduler 문서가 필요하다.

```text
Loader
  모델을 올린다.

Executor
  하나의 실행 단위를 수행한다.

Scheduler
  어떤 실행 단위를 언제 묶어 Executor에 보낼지 결정한다.
```
