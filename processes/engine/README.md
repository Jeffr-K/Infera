# Engine Process

## 정의

Engine은 Infera의 범용 모델 실행 Data Plane이다.

할당받은 Model Deployment와 Device를 소유하고, 요청을 실제 실행 가능한 Batch 또는
Job으로 변환해 Driver에 전달한다. 모델 Weight, 실행 중간 상태, KV Cache와 장치
Memory는 Engine 프로세스의 장애 경계 안에 둔다.

Engine은 LLM 전용 Worker가 아니다. Text Generation을 첫 Workload로 구현하더라도
Embedding, Reranking, Vision, Speech, Diffusion과 외부 추론 Runtime을 동일한
실행 계약 아래 수용해야 한다.

```text
Gateway
   │ normalized request
   ▼
Scheduler
   │ placement / routing decision
   ▼
Engine
   │ execution plan
   ▼
Driver
   │
   ▼
CPU / Metal / CUDA / External Runtime
```

## 다른 프로세스와의 경계

### Gateway

Gateway는 외부 프로토콜 경계다.

- HTTP, gRPC, OpenAI 호환 API
- 인증 정보 전달
- 요청 형식 검증과 정규화
- Streaming 응답 변환
- 외부 오류 형식 변환

Engine은 HTTP Route, API Key 또는 OpenAI DTO를 알지 않는다.

### Scheduler

Scheduler는 Fleet 또는 Deployment 수준의 결정을 담당한다.

- 요청을 받을 Engine 선택
- Model Replica와 Device Placement
- 전역 Admission과 Quota
- Load, Queue, Data locality 기반 Routing
- 장애가 난 Engine 우회

Engine 내부에도 실행 순서를 결정하는 Local Scheduler가 존재할 수 있다. 두
Scheduler의 책임은 다음처럼 구분한다.

```text
processes/scheduler
  "어느 Engine에서 실행할 것인가?"

processes/engine
  "이 Engine의 장치에서 언제, 어떤 Batch로 실행할 것인가?"
```

### Cluster

Cluster는 Production Control Plane의 분산 상태를 관리한다.

- Node와 Engine membership
- Deployment desired state
- Lease와 heartbeat
- Replica reconciliation
- Cluster topology

Engine은 Cluster의 Source of Truth가 아니다. 자신에게 할당된 Deployment의 실제
상태만 보고한다.

### Desktop과 CLI

로컬 모드에서는 Desktop 또는 CLI가 Control Library를 통해 Engine을 직접 실행할 수
있다. Production에서는 Scheduler와 Cluster가 Engine lifecycle을 관리한다.

양쪽은 동일한 Engine Binary, Wire Protocol, ModelSpec과 Driver 계약을 사용한다.

```text
Local
  Desktop/CLI → Engine

Production
  Gateway → Scheduler → Engine Pool
                  ▲
                  │
                Cluster
```

## 핵심 책임

### 1. Engine lifecycle

- Protocol handshake와 version negotiation
- Engine identity와 Capability 보고
- Readiness와 heartbeat
- Graceful drain과 shutdown
- Host 또는 Control Plane 연결 종료 감지
- Crash 격리와 진단 정보 제공

### 2. Model deployment

- 검증된 ModelSpec 수신
- Artifact와 Driver 호환성 검증
- Driver 선택 또는 지정된 Driver 확인
- 모델 Load, Warmup, Ready 전환
- Drain 후 Unload
- 실제 Model revision과 Artifact digest 보고

Engine은 모델 Registry의 Source of Truth가 아니며 임의로 모델 이름을 해석하거나
Artifact를 검색하지 않는다.

### 3. Device와 Memory 소유

- 할당된 CPU, GPU 또는 Accelerator Context 소유
- Model Weight와 Runtime Workspace 소유
- KV Cache, Recurrent State, Latent 등 실행 상태 소유
- Memory Budget과 Watermark 집행
- OOM을 프로세스 전체 Crash가 아닌 구조화된 실행 오류로 변환
- Device synchronization과 Buffer 생명주기 관리

### 4. Local execution planning

Workload 특성에 따라 실행 단위를 구성한다.

- Text Generation: Prefill, Decode, Continuous Batching
- Embedding: 길이 기반 Dynamic Batching
- Reranking: Query–Document Pair Batching
- Vision: Image shape와 Token Budget 기반 Batching
- Diffusion: Step, Resolution, Scheduler 기준 Job 실행
- Speech: Chunk와 Stream 상태 관리

모든 Workload에 KV Cache나 Token Step Scheduler를 강제하지 않는다.

### 5. Driver 실행

Engine은 Driver의 Capability를 조회하고 실행 계획을 검증한다.

```text
describe
validate
load
execute
cancel
observe
unload
```

Driver 예시:

- llama.cpp
- Candle
- ONNX Runtime
- TensorRT
- vLLM Bridge
- Triton Bridge
- OpenAI-compatible Remote Driver

Driver는 물리 Buffer Layout, Kernel 호출, Runtime 고유 오류와 장치 세부사항을
소유한다. Engine은 특정 Driver의 FFI 타입이나 내부 Pointer를 상위 프로세스에
노출하지 않는다.

### 6. 요청 상태와 취소

- Request 또는 Job 상태 전이
- Deadline과 Cancellation 전파
- Queue와 실행 중 요청 구분
- 부분 Streaming 결과 전달
- 완료 원인과 사용량 집계
- 취소 후 실행 상태와 Memory 회수

### 7. Backpressure

- Engine Queue 크기 제한
- Token, Pixel, Audio duration 등 Workload별 Budget
- Device Memory Reservation
- 실행 중인 Batch와 신규 Admission 균형
- 과부하 상태와 재시도 가능 여부 보고

Engine은 무제한 Queue를 제공하지 않는다. 상위 Scheduler가 다른 Engine으로
Routing할 수 있도록 현재 수용 가능량을 보고한다.

### 8. 관측성

- Queue depth와 queue wait
- Model load와 warmup 시간
- Batch 크기와 장치 활용률
- Workload별 처리량
- TTFT와 inter-token latency
- End-to-end execution latency
- Memory와 KV Cache 사용량
- Driver 오류와 Engine restart
- 실제 Model revision, Driver version, Device plan

Prompt, 응답 본문, 인증 정보는 기본 로그에 기록하지 않는다.

## 명시적 비책임

Engine은 다음 기능을 소유하지 않는다.

- 외부 HTTP/gRPC API
- 사용자 로그인과 API Key 검증
- Tenant quota의 Source of Truth
- 전역 Request Routing
- Cluster membership의 Source of Truth
- Model Catalog 검색
- Artifact Registry의 Source of Truth
- Desktop UI
- CLI 명령 해석
- 장기 보관용 사용자 데이터
- 학습과 Fine-tuning Pipeline

이 기능이 필요하면 Gateway, Scheduler, Cluster 또는 재사용 가능한 `crates/`
Library에서 제공한다.

## 프로세스 단위

초기 원칙은 하나의 Engine 프로세스가 하나의 격리된 실행 단위를 소유하는 것이다.

```text
Engine Process
├── one or more Model Deployments
├── one Device Group
├── one Driver Runtime
└── bounded execution queues
```

PoC에서는 한 Engine에 한 모델, 한 Driver, 한 Device Group으로 시작한다. 이후
Multi-model Engine을 지원하더라도 다음 조건을 만족해야 한다.

- 모델별 Memory Budget을 분리할 수 있다.
- 하나의 Driver 장애가 다른 Deployment에 미치는 영향을 설명할 수 있다.
- Drain과 Unload를 Deployment 단위로 수행할 수 있다.
- 장애 격리보다 모델 공유의 이점이 큰 경우에만 함께 배치한다.

## 상태 모델

### Engine 상태

```text
Starting
  → Handshaking
  → Idle
  → Serving
  → Draining
  → Stopped

Starting/Handshaking/Idle/Serving/Draining
  → Failed
```

### Deployment 상태

```text
Absent
  → Loading
  → Warming
  → Ready
  → Draining
  → Unloading
  → Absent

Loading/Warming/Ready/Draining/Unloading
  → Failed
```

Engine process가 살아 있다는 사실만으로 Model Deployment가 Ready인 것은 아니다.
Engine health와 Deployment readiness를 별도로 보고한다.

## 요청 흐름

```text
1. Engine이 Model Deployment를 Load한다.
2. Driver가 Model과 Device Capability를 검증한다.
3. Warmup이 완료되면 Deployment가 Ready가 된다.
4. Engine이 정규화된 Execute Request를 받는다.
5. Workload별 Local Scheduler가 요청을 Admit한다.
6. Engine이 Batch 또는 Job을 구성한다.
7. Driver가 실제 실행을 수행한다.
8. Engine이 Chunk 또는 최종 결과를 상위 프로세스로 보낸다.
9. 완료 또는 취소 후 실행 상태와 Memory를 회수한다.
```

## Wire 계약

Engine의 Wire Protocol은 외부 API와 분리한다.

최소 제어 메시지:

```text
Hello
HelloAck
DescribeCapabilities
LoadDeployment
DrainDeployment
UnloadDeployment
Health
Shutdown
Error
```

최소 실행 메시지:

```text
Execute
Cancel
OutputChunk
Completed
Usage
EngineStats
```

모든 메시지는 Protocol Version, Message ID, Engine ID, Deployment ID를 통해
상관관계를 추적할 수 있어야 한다.

## 성능 원칙

1. 외부 API 형식을 Engine 내부 Hot Path에 전달하지 않는다.
2. 요청마다 Thread나 Process를 생성하지 않는다.
3. Queue와 Memory에는 명시적인 상한을 둔다.
4. 불필요한 Serialization과 Buffer 복사를 측정하고 줄인다.
5. Driver가 제공하는 Native Batching과 Cache 기능을 활용할 수 있어야 한다.
6. 최적화를 활성화하기 전에 Capability와 Memory 비용을 검증한다.
7. Throughput만이 아니라 TTFT, Tail Latency와 취소 반응 시간을 함께 측정한다.
8. 성능 회귀는 고정 Workload와 Hardware Profile로 자동 검출한다.

## 장애와 복구

- Engine Crash는 Gateway, Scheduler, Desktop 또는 CLI를 종료시키지 않는다.
- 진행 중 요청은 자동 재실행하지 않고 실패 원인을 반환하는 것이 기본이다.
- 상위 Scheduler가 재실행 안전성을 판단할 수 있도록 실행 시작 여부를 보고한다.
- 반복적으로 실패하는 Model Deployment는 Failed 상태로 전환한다.
- Engine 재시작 후 이전 장치 Pointer나 Cache Handle을 재사용하지 않는다.
- Artifact와 ModelSpec은 digest로 다시 검증한다.
- Shutdown Timeout이 지나면 상위 Controller가 강제 종료할 수 있다.

## 보안

- 로컬 IPC Endpoint는 사용자 전용 Runtime Directory에 생성한다.
- Production 통신은 상호 인증된 Transport를 사용한다.
- Engine은 전달받은 Artifact 경로가 허용된 Store 내부인지 검증한다.
- 임의 Dynamic Library와 Remote Code 실행은 기본 거부한다.
- Driver별 권한과 파일 시스템 접근을 최소화한다.
- Tenant가 다른 요청 사이의 Cache 공유는 명시적 정책 없이는 허용하지 않는다.
- Prompt와 결과는 기본 로그와 Metric Label에서 제외한다.

## 로컬과 Production의 동일성

로컬과 Production에서 달라지는 것은 Engine 구현이 아니라 배치와 제어 Topology다.

| 항목 | 로컬 | Production |
|---|---|---|
| Engine 실행 주체 | Desktop/CLI Control | Cluster/Node Controller |
| Transport | Unix Socket/Named Pipe | Unix Socket 또는 mTLS RPC |
| Engine 수 | 일반적으로 1 | 여러 Node와 Replica |
| Device | CPU/Metal/단일 GPU | 단일·다중 GPU |
| Routing | 직접 연결 | Scheduler |
| 인증 | Local bootstrap identity | Workload identity/mTLS |
| 관측 | Local logs | 중앙 Metrics/Tracing |

같은 ModelSpec, Driver Capability, Wire Message와 상태 모델을 사용해야 한다.

## 구현 단계

### Phase 1 — Process Boundary

- Engine Binary
- Handshake
- Capability
- Health
- Shutdown
- Crash와 Timeout 감지

GPU와 실제 모델 없이 검증한다.

### Phase 2 — Fake Driver

- 범용 ModelSpec
- Driver Capability
- Load/Execute/Cancel/Unload
- Streaming fixture
- 오류와 상태 전이

### Phase 3 — First Native Driver

- GGUF
- llama.cpp
- CPU 또는 Metal
- 단일 Text Generation 요청
- 실제 Memory와 사용량 보고

### Phase 4 — Multi-request Runtime

- Local Scheduler
- Continuous/Dynamic Batching
- Workload Budget
- KV Cache Block 관리
- Backpressure와 Preemption

### Phase 5 — Universal Workloads

- Embedding
- Reranking
- 비-LLM Driver
- Workload별 Batch 정책

### Phase 6 — Production Engine

- 다중 Engine Routing
- GPU Placement
- Graceful Drain
- Remote Transport
- 중앙 관측
- Multi-GPU Device Group

## 현재 Scaffold

현재 `processes/engine`은 Cargo Library 기본 Scaffold 상태다. 목표 형태는 독립적으로
실행 가능한 Engine 프로세스이므로 구현 시 Binary Entry Point가 필요하다.

기능 구현 전에 다음을 먼저 확정한다.

- Package와 Binary 이름
- Engine 하나가 소유하는 Deployment 수
- Local Scheduler와 전역 Scheduler의 계약
- Wire Transport와 Codec
- Driver가 소유하는 물리 Memory와 Engine이 소유하는 논리 상태의 경계
