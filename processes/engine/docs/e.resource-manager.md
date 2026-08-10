# Resource Manager

## 목적

Resource Manager는 Engine이 사용할 CPU, Accelerator와 Memory의 가용량, 예약,
사용량과 해제를 관리한다.

Planner는 Resource Snapshot을 읽고, Deployment Manager는 Plan에 따라 Resource를
예약하며, Loader와 Executor는 예약 범위 안에서 사용한다.

## 선행 문서

- [d.planner.md](d.planner.md)

## 책임

- Device discovery와 Hardware Profile
- Host/GPU Memory Snapshot
- Deployment별 Reservation
- Weight, Workspace, Cache Budget 분리
- Soft/Hard Watermark
- Reservation commit/release
- 실제 사용량과 계획 차이 보고
- Device loss와 Memory pressure Event

## 비책임

- 실행 Driver 선택
- 요청 우선순위
- Artifact 저장 공간 관리
- Cluster 전역 GPU Placement
- Driver 내부 Allocator 구현

## Memory 모델

```text
device_memory
  = weights
  + runtime_workspace
  + execution_state
  + temporary_buffers
  + driver_overhead
  + safety_margin
```

Workload별 `execution_state`는 다르다.

- Generation: KV Cache
- Diffusion: Latent와 Step Workspace
- Speech: Stream State
- Embedding/Rerank: Batch Tensor

## Reservation

```text
Proposed
  → Reserved
  → Committed
  → Released

Proposed/Reserved
  → Rejected/Expired
```

Reservation은 TTL을 가져 고아 예약이 영구적으로 Capacity를 점유하지 않게 한다.

## Watermark

- Soft: 신규 Admission 또는 Load를 제한
- Hard: 추가 할당을 거부
- Emergency: Drain, Eviction 또는 Engine 격리

Process OOM에 의존해 Capacity 부족을 탐지하지 않는다.

## Device Group

```text
DeviceGroup
├── CPU
├── Metal device
├── CUDA device(s)
├── Tensor Parallel ranks
└── Remote capacity handle
```

Remote Driver의 Resource는 로컬 VRAM이 아니라 원격 Deployment Capacity와 동시 실행
한도로 표현할 수 있다.

## 구현 단계

1. CPU/Host Memory Fixture
2. Resource Snapshot
3. Reservation과 Release
4. Deployment별 Budget
5. Watermark Event
6. 실제 사용량 Reconciliation
7. Metal/CUDA Provider
8. Multi-device Group

## 완료 기준

- [ ] 중복 예약으로 Capacity가 초과되지 않는다.
- [ ] 실패와 취소에서 Reservation이 반환된다.
- [ ] 계획 사용량과 실제 사용량을 별도로 기록한다.
- [ ] Hard Limit 이전에 구조화된 오류를 반환한다.
- [ ] Driver가 보고한 사용량을 Deployment별로 집계한다.
- [ ] Device Provider 없이 Fake Snapshot 테스트가 가능하다.

