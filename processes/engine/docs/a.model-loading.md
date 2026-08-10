# Model Loading

## 결론

Ollama와 vLLM 모두 요청을 처리하기 전에 모델을 실행 가능한 상태로 Load한다. Infera의
Engine도 이 책임을 가진다.

다만 `Load`를 단순히 모델 파일을 RAM이나 VRAM에 복사하는 작업으로 정의하면 부족하다.
Infera에서 Load는 다음 전체 과정을 의미한다.

```text
ModelSpec 확인
  → Artifact 검증
  → Driver 선택
  → Device/Memory 계획
  → Weight 및 Runtime 초기화
  → 실행 상태와 Cache 준비
  → Warmup
  → Capability 검증
  → Ready 공개
```

Engine은 모델을 “가지고 있는” 프로세스가 아니라 모델을 “실행 가능한
Deployment”로 만드는 프로세스다.

## Ollama와 vLLM에서의 Load

### Ollama

Ollama는 요청된 모델을 Memory에 올리고 일정 시간 유지한다. `keep_alive`로 Resident
시간을 제어할 수 있고, `0`이면 요청 후 즉시 Unload하며 음수이면 계속 유지할 수
있다. 새 모델을 Load할 Memory가 부족하면 기존 모델 상태와 가용 Memory에 따라
요청이 대기한다.

Ollama가 보여주는 핵심은 사용자 경험이다.

```text
모델 요청
  → 필요하면 자동 Load
  → 요청 실행
  → keep-alive 동안 Resident
  → 유휴 또는 명시적 요청으로 Unload
```

### vLLM

vLLM은 Worker의 Model Runner가 모델 Weight를 Load하고 Device Memory 사용량을
측정한다. Engine Core는 Model Executor, Scheduler와 KV Cache 초기화를 함께
조정한다.

vLLM이 보여주는 핵심은 Serving Runtime의 준비 과정이다.

```text
Worker/Device 초기화
  → Weight Load
  → Parallel Runtime 준비
  → KV Cache 크기 결정과 초기화
  → Scheduler 준비
  → Serving
```

### Infera

Infera는 두 접근을 결합하되 특정 Runtime에 종속되지 않는다.

- Ollama처럼 로컬에서 자동 Load/Unload와 Keep-alive를 제공한다.
- vLLM처럼 Memory, Cache, Warmup과 Ready 상태를 명시적으로 관리한다.
- llama.cpp, ONNX Runtime처럼 In-process Driver를 사용할 수 있다.
- vLLM, Triton처럼 별도 Server를 Bridge Driver로 사용할 수 있다.
- LLM뿐 아니라 Embedding, Rerank, Vision, Speech, Diffusion을 다룬다.

## Load 대상의 구분

다음 개념을 하나의 `model` 문자열로 합치지 않는다.

### Artifact

저장소에 존재하는 불변 파일이다.

```text
sha256 digest
format
size
media type
local path
source
```

Artifact가 존재한다고 해서 실행할 수 있는 것은 아니다.

### ModelSpec

Artifact를 어떤 모델로 해석할지 정의한다.

```text
model identity
revision
capabilities
architecture
artifacts
input/output schema
runtime requirements
supported drivers
```

### DeploymentSpec

모델을 어디서 어떤 정책으로 실행할지 정의한다.

```text
deployment_id
model revision
driver policy
device plan
memory budget
replica policy
runtime options
keep-alive policy
security context
```

### DeploymentHandle

Load에 성공한 Engine 내부 실행 Handle이다.

```text
deployment_id
resolved model revision
selected driver
device allocation
runtime capabilities
memory usage
ready timestamp
driver-specific opaque handle
```

상위 프로세스에 Driver 내부 Pointer나 객체를 노출하지 않는다.

## Load 상태 모델

```text
Absent
  → Resolving
  → Validating
  → Planning
  → Loading
  → Warming
  → Ready
  → Draining
  → Unloading
  → Absent
```

모든 진행 상태에서 `Failed`로 전이할 수 있다.

### 상태 의미

| 상태 | 의미 |
|---|---|
| Absent | Engine에 Deployment가 없음 |
| Resolving | ModelSpec과 Artifact 위치를 해석 |
| Validating | Digest, Format, Driver Capability 검증 |
| Planning | Device와 Memory 실행 계획 생성 |
| Loading | Weight와 Runtime Resource 생성 |
| Warming | Kernel, Graph, Buffer와 대표 입력 검증 |
| Ready | 신규 요청을 받을 수 있음 |
| Draining | 신규 요청을 거부하고 기존 요청 완료 대기 |
| Unloading | Driver와 Device Resource 해제 |
| Failed | Load 또는 Runtime 준비 실패 |

`Loading`이 끝났다고 바로 `Ready`가 되는 것은 아니다. Warmup과 실제 Capability
검증을 통과해야 한다.

## Load Pipeline

### 1. 요청 수신

Engine은 상위 Control Plane에서 정규화된 `LoadDeployment` 요청을 받는다.

최소 입력:

```text
request_id
deployment_id
model_spec
artifact_handles
driver_policy
device_constraints
memory_budget
runtime_options
```

Engine은 Registry 이름을 임의로 검색하거나 인터넷에서 Artifact를 내려받지 않는다.
다운로드와 저장은 Control Plane 또는 Artifact Store 책임이다.

### 2. Artifact 검증

- 파일 존재 여부
- SHA-256 Digest
- 파일 크기
- Format과 Header
- Manifest와 Artifact 일치
- 허용된 저장 경로
- 필요한 Tokenizer, Adapter, Config

Remote Driver라면 로컬 파일 대신 Remote Model identity와 endpoint policy를 검증한다.

### 3. Driver 선택

Driver 선택 기준:

- Model capability
- Artifact format
- Architecture
- Hardware
- Precision과 Quantization
- 필요한 Context 또는 Shape
- Streaming/Batching
- Parallelism
- 운영 정책

```text
ModelSpec + DeploymentSpec + HardwareProfile
  → Driver candidates
  → Validate
  → ExecutionPlan
```

선택 결과에는 이유와 탈락한 후보의 이유를 남긴다.

```text
selected: llamacpp
reason: GGUF + Metal 지원

rejected:
  onnx: artifact format unsupported
  remote-vllm: local-only policy
```

### 4. Device와 Memory 계획

Load 전에 최소한 다음 Memory를 추정한다.

```text
weights
runtime workspace
execution cache
temporary load buffer
compiled graph
adapter
safety margin
```

Text Generation이면 KV Cache Budget을 포함한다. Diffusion이면 Latent와 Step
Workspace, Embedding이면 최대 Batch Tensor를 고려한다.

Memory가 부족할 때 Load를 시도해 Process OOM을 내는 것보다 계획 단계에서
구조화된 오류로 거절하는 것이 기본이다.

### 5. Driver Load

Native Driver:

- Device Context 초기화
- Weight mapping 또는 복사
- Tensor layout 변환
- Quantization metadata 적용
- Adapter 적용
- Runtime workspace 생성
- 실행 Handle 반환

Bridge Driver:

- Remote endpoint 연결
- Remote model/deployment 확인
- 필요하면 Remote Load 또는 Replica 준비 요청
- Ready probe
- Capability snapshot
- Remote deployment handle 반환

Remote Driver의 `Load`는 Weight를 Infera 프로세스에 복사한다는 뜻이 아니다.
요청을 안정적으로 실행할 수 있는 Remote Deployment를 확보한다는 뜻이다.

### 6. Runtime State 준비

Workload별로 필요한 상태가 다르다.

| Workload | 준비할 상태 |
|---|---|
| Text Generation | KV Cache Pool, Sampling, Token Budget |
| Embedding | Batch Workspace, Pooling |
| Reranking | Pair Batch Workspace |
| Vision | Image preprocessing와 Tensor shape |
| Diffusion | Pipeline, Scheduler, Latent Workspace |
| Speech | Audio frontend와 Streaming state |

모든 Driver에 KV Cache 초기화를 요구하지 않는다.

### 7. Warmup

Warmup은 단순한 성능 예열이 아니라 Load 검증의 일부다.

- 최소 대표 입력 실행
- Kernel lazy initialization
- Graph 또는 JIT compile
- Device 오류 확인
- 출력 Shape와 dtype 확인
- 실제 Peak Memory 측정
- Streaming 또는 Step 실행 확인

Warmup 입력은 사용자 데이터가 아닌 Driver별 고정 Fixture를 사용한다.

### 8. Ready 전환

다음 조건을 모두 충족해야 Ready다.

- Artifact 검증 완료
- Driver Load 성공
- Device와 Runtime 상태 준비
- Warmup 성공
- 실제 Memory가 Hard Limit 이내
- Capability snapshot 생성
- Health probe 성공

Ready 응답:

```text
deployment_id
model_revision
driver
driver_version
devices
capabilities
memory
loaded_at
ready_at
```

## Load 계약

권장 제어 메시지:

```text
LoadDeployment
LoadProgress
DeploymentReady
LoadFailed
DrainDeployment
UnloadDeployment
DeploymentUnloaded
```

Load는 오래 걸릴 수 있으므로 진행 상태를 Event로 제공한다.

```text
Resolving  5%
Validating 15%
Planning   25%
Loading    30–80%
Warming    80–95%
Ready      100%
```

퍼센트는 정확한 시간 예측이 아니라 단계 가시성을 위한 값이다. Driver가 실제
진행률을 제공하지 않으면 거짓 정밀도를 만들지 않는다.

## Idempotency와 동시성

동일한 `deployment_id + model_revision + execution_plan_digest`의 Load 요청은
Idempotent해야 한다.

```text
이미 Ready
  → 기존 DeploymentHandle 반환

동일 Load 진행 중
  → 진행 중 Operation에 Join

다른 Revision이 같은 Deployment ID로 Load 요청
  → Conflict 또는 명시적 Replace Workflow
```

동일 Device에 여러 대형 모델을 동시에 Load하면 Host RAM과 VRAM의 임시 사용량이
급증할 수 있다. Engine은 Load 동시성에도 별도 Budget을 둔다.

## Keep-alive와 Unload

Load 정책:

- Eager: Engine 시작 또는 Deployment 적용 시 Load
- Lazy: 첫 요청 시 Load
- Preload: 운영자가 명시적으로 Load

Resident 정책:

- 요청 기반 keep-alive
- Deployment 기본 TTL
- 항상 Resident
- Memory pressure 기반 Eviction
- 운영자 Pin

Unload는 다음 순서를 따른다.

```text
Ready
  → Draining
  → 신규 요청 중단
  → 실행 중 요청 완료/취소
  → Cache와 Runtime State 해제
  → Driver unload
  → Device Memory 확인
  → Absent
```

강제 Unload는 진행 중 요청을 실패시키므로 별도의 명시적 옵션이어야 한다.

## Model 교체

같은 Deployment ID의 Revision 교체는 in-place pointer 교체가 아니라 상태 전이로
관리한다.

안전한 기본 흐름:

```text
Revision B Load/Warmup
  → B Ready
  → Routing을 B로 전환
  → Revision A Drain
  → A Unload
```

Memory가 두 Revision을 동시에 유지할 수 없으면:

```text
A Drain/Unload
  → B Load
  → 일시적 Unavailable
```

선택한 전략과 예상 중단 시간을 상위 Scheduler에 보고한다.

## 오류 분류

| 오류 | 의미 |
|---|---|
| artifact_not_found | 필요한 Artifact가 없음 |
| artifact_corrupt | Digest 또는 Format 검증 실패 |
| unsupported_model | Driver가 Architecture를 지원하지 않음 |
| unsupported_capability | 요청 Capability를 제공할 수 없음 |
| no_compatible_driver | 가능한 Driver가 없음 |
| device_unavailable | 지정 Device를 사용할 수 없음 |
| insufficient_memory | 계획 또는 Load 중 Memory 부족 |
| driver_load_failed | Driver 고유 Load 실패 |
| warmup_failed | 대표 실행 실패 |
| load_timeout | 제한 시간 초과 |
| deployment_conflict | 동일 ID에 다른 Revision/Plan이 충돌 |
| unload_failed | Resource 해제 실패 |

오류에는 단계, 재시도 가능 여부, Driver 원인, 필요한 Memory와 가용 Memory를
포함한다.

## 관측 지표

- Load 요청 수와 성공/실패
- 단계별 Load 시간
- Weight Load Throughput
- Warmup 시간
- 계획 Memory와 실제 Peak Memory
- Model/Runtime/Cache별 Memory
- Ready까지 걸린 시간
- Load Queue 길이
- 동시 Load 수
- Keep-alive hit
- Unload와 Eviction 원인
- Unload 후 회수된 Memory
- Driver와 Hardware별 실패율

Model Artifact 경로나 사용자 Token은 Metric Label로 사용하지 않는다. Model revision과
Deployment ID는 Cardinality 정책을 적용한다.

## 보안

- Engine은 허용된 Artifact Store 내부 경로만 읽는다.
- Digest 검증 전 Artifact를 실행하지 않는다.
- Remote Code와 임의 Dynamic Library Load는 기본 거부한다.
- Driver Plugin은 신뢰 정책과 서명을 적용할 수 있어야 한다.
- Remote Driver 자격 증명은 Secret Handle로 전달한다.
- 자격 증명과 Model Source Token을 로그에 남기지 않는다.
- ModelSpec의 실행 옵션은 Allowlist 기반으로 검증한다.

## 첫 구현 범위

첫 Model Load PoC는 GPU 없이 Fake Driver로 검증한다.

```text
LoadDeployment
  → ModelSpec 검증
  → Fake Driver 선택
  → Memory Plan
  → Fake Load
  → Warmup
  → Ready
  → Execute fixture
  → Drain
  → Unload
```

완료 기준:

- [ ] 동일 Load 요청이 Idempotent하다.
- [ ] 상태 전이가 Event로 관측된다.
- [ ] 잘못된 Artifact와 Capability를 Load 전에 거절한다.
- [ ] Memory Plan 실패가 구조화된 오류로 반환된다.
- [ ] Warmup 실패 시 Ready가 되지 않는다.
- [ ] Load 취소와 Timeout이 Resource를 정리한다.
- [ ] Drain 중 신규 요청을 받지 않는다.
- [ ] Unload 후 Driver Resource가 남지 않는다.
- [ ] Engine Crash가 상위 프로세스를 종료시키지 않는다.
- [ ] GPU와 외부 Network 없이 통합 테스트가 가능하다.

그다음 llama.cpp Driver로 GGUF Load를 연결하고 CPU 또는 Metal에서 실제 Memory,
Warmup과 Unload를 검증한다.

## 참고

- [Ollama FAQ: 모델 Preload, Keep-alive와 Unload](https://docs.ollama.com/faq)
- [Ollama Generate API: Load duration과 Keep-alive](https://docs.ollama.com/api/generate)
- [vLLM Engine Core](https://docs.vllm.ai/en/stable/api/vllm/v1/engine/core/)
- [vLLM GPU Model Runner](https://docs.vllm.ai/en/stable/api/vllm/v1/worker/gpu/model_runner/)
