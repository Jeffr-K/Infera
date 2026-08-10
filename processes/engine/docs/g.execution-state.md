# Execution State

## 목적

Execution State는 요청 실행 중 유지해야 하는 Model/Workload별 상태를 관리한다.
KV Cache는 그중 하나이며 모든 모델에 공통으로 강제하지 않는다.

## 선행 문서

- [b.executor.md](b.executor.md)
- [f.local-scheduler.md](f.local-scheduler.md)

## 상태 종류

```text
ExecutionState
├── AttentionKv
├── EncoderDecoder
├── Recurrent
├── Diffusion
├── SpeechStream
└── DriverDefined
```

## 책임

- 요청별 상태 생성과 소유권
- 상태 크기와 Resource 사용량 보고
- Scheduler/Executor Handle 제공
- 취소와 완료 시 해제
- 공유 상태의 참조 수
- Prefix/Session 상태의 격리
- Driver 상태의 안전한 Opaque Handle

## 비책임

- Weight와 Artifact 관리
- 전역 Cache 서비스
- Scheduler 우선순위
- Driver 물리 Buffer Layout

## KV Cache

Text Generation에서는 다음을 관리할 수 있다.

- 논리 Block Table
- Sequence와 Block 연결
- Free Block Pool
- Prefix 공유와 Copy-on-Write
- Eviction과 Preemption
- 사용 Token/Byte

실제 Device Buffer와 Attention Kernel Layout은 Driver 책임이다.

## 생명주기

```text
Allocated
  → Active
  → Shared/Idle
  → Released

Allocated/Active/Shared/Idle
  → Invalidated
```

Worker/Engine 재시작, Model revision 변경과 Driver 교체 시 이전 Handle을
무효화한다.

## 격리

- Tenant 또는 Trust Domain이 다른 Prefix 상태는 기본 공유하지 않는다.
- Prompt와 상태 내용을 로그에 기록하지 않는다.
- Driver Handle을 외부 프로세스에 직접 노출하지 않는다.
- Cache hit timing이 정보 유출 경로가 될 수 있음을 고려한다.

## 구현 단계

1. Fake 요청 상태
2. 소유권과 자동 Release
3. 사용량 Accounting
4. Generation KV 논리 Block
5. Prefix Sharing
6. Workload별 State Provider
7. Offload/Quantization Capability

## 완료 기준

- [ ] 완료와 취소 후 상태가 누수되지 않는다.
- [ ] Driver 실패 시 관련 상태를 무효화한다.
- [ ] 상태 사용량이 Resource Manager와 일치한다.
- [ ] KV Cache가 필요 없는 모델을 지원한다.
- [ ] 공유 상태는 Reference Count와 격리 정책을 따른다.
- [ ] Engine 재시작 후 오래된 Handle을 거부한다.

