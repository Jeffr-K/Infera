# Local Scheduler

## 목적

Local Scheduler는 이 Engine 안에서 어떤 요청을 언제, 어떤 Batch 또는 Job으로
Executor에 보낼지 결정한다.

```text
processes/scheduler
  어느 Engine으로 보낼 것인가?

Engine Local Scheduler
  이 Engine에서 언제, 무엇과 함께 실행할 것인가?
```

## 선행 문서

- [b.executor.md](b.executor.md)
- [e.resource-manager.md](e.resource-manager.md)

## 책임

- Admission과 Queue 상한
- Priority, Deadline과 Fairness
- Workload별 Batch/Job 구성
- Executor 가용성 확인
- Resource Budget 반영
- Cancellation과 Timeout 제거
- Backpressure 상태 보고
- 실행 결과로 Queue 상태 갱신

## 비책임

- Engine 간 Routing
- Replica Placement
- Weight Load
- Driver Kernel 구현
- 사용자 Quota의 Source of Truth

## Workload별 정책

### Text Generation

- Prefill과 Decode
- Chunked Prefill
- Token Budget
- KV Cache 가용 Block
- Streaming 지연 제한

### Embedding/Reranking

- 입력 길이 Bucket
- 최대 Batch Element/Tokens
- 짧은 요청의 무기한 대기 방지

### Diffusion

- Resolution과 Step 수
- Pipeline 호환성
- 긴 Job의 공정성

### Streaming Speech

- Chunk Deadline
- Stream continuity
- 실시간 요청 우선순위

## 요청 상태

```text
Submitted
  → Admitted
  → Queued
  → Scheduled
  → Running
  → Completed

Submitted/Admitted/Queued/Scheduled/Running
  → Cancelled/TimedOut/Failed
```

## Backpressure

- Queue Full은 명시적 오류로 반환한다.
- 대기 시간을 무제한으로 늘리지 않는다.
- 상위 Scheduler가 다른 Engine을 선택할 수 있게 Capacity를 보고한다.
- 느린 Output Consumer가 실행 Queue를 무제한 점유하지 않게 한다.

## 구현 단계

1. 단일 FIFO Queue
2. Queue Limit과 Cancellation
3. Deadline
4. Fake Executor Batch
5. Workload Budget
6. Generation Prefill/Decode
7. Fairness와 Priority
8. Cache-aware Scheduling

## 완료 기준

- [ ] Queue 상한이 적용된다.
- [ ] 취소된 요청은 실행되지 않는다.
- [ ] Deadline이 지난 요청은 제거된다.
- [ ] Executor 실패가 Queue 전체를 멈추지 않는다.
- [ ] Workload별 Budget이 분리된다.
- [ ] 긴 요청이 짧은 요청을 무기한 막지 않는다.
- [ ] 결정적인 Clock과 Fake Executor로 테스트 가능하다.

