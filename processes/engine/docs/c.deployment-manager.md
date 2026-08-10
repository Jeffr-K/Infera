# Deployment Manager

## 목적

Deployment Manager는 Loader, Executor와 Resource를 조율해 Model Deployment의
전체 생명주기를 관리한다. 개별 컴포넌트가 성공했다고 즉시 Serving 상태로 공개하지
않고, 모든 준비 조건을 확인한 뒤 최종 `Ready`를 결정한다.

```text
DeploymentSpec
  → Plan
  → Reserve
  → Load
  → Create Executor
  → Warmup
  → Ready
  → Drain
  → Unload
```

## 선행 문서

- [a.model-loading.md](a.model-loading.md)
- [b.executor.md](b.executor.md)

## 책임

- Deployment ID와 Revision 관리
- 상태 전이와 Event 발행
- Load 요청의 Idempotency
- Planner, Resource Manager, Loader, Executor 호출 순서
- Timeout과 Cancellation
- 실패 단계의 역순 Rollback
- Warmup 결과와 Memory 확인
- Ready/Readiness 판정
- Revision 교체
- Drain과 Unload

## 비책임

- Artifact 다운로드
- Driver별 Weight 파싱
- 실제 Kernel 실행
- 전역 Replica Placement
- 외부 API와 사용자 인증

## 상태 모델

```text
Absent
  → Planning
  → Reserving
  → Loading
  → Initializing
  → Warming
  → Ready
  → Draining
  → Unloading
  → Absent

모든 진행 상태 → Failed
```

각 상태 전이는 단일 Operation ID에 연결하고 시작 시각, 완료 시각과 실패 원인을
기록한다.

## 최소 인터페이스

```text
load(deployment_spec) → operation
status(deployment_id) → deployment_status
drain(deployment_id, deadline) → operation
unload(deployment_id, force) → operation
replace(deployment_id, new_revision) → operation
list() → deployment_status[]
```

`load`는 장시간 작업이므로 즉시 최종 결과를 기다리게 하기보다 Operation과 상태
Event를 제공한다.

## Idempotency

동일한 아래 조합은 같은 Deployment로 취급한다.

```text
deployment_id
model_revision
execution_plan_digest
```

- 이미 Ready면 기존 Handle을 반환한다.
- 같은 Load가 진행 중이면 기존 Operation에 Join한다.
- 다른 Revision 또는 Plan이면 Conflict 또는 Replace로 처리한다.

## Rollback

실패 시 생성 역순으로 Resource를 정리한다.

```text
Executor shutdown
  → LoadedModel unload
  → Device/Memory reservation release
  → Runtime directory cleanup
  → Failed event
```

Rollback 실패는 원래 실패를 덮지 않고 추가 진단 정보로 기록한다.

## Revision 교체

Memory가 허용되면 Ready-before-switch를 사용한다.

```text
Revision B Load/Warmup
  → B Ready
  → Routing 전환
  → A Drain
  → A Unload
```

동시 상주가 불가능하면 중단 시간을 명시하고 A를 먼저 Unload한다.

## 구현 단계

1. 상태와 상태 전이 검증
2. Operation ID와 Event
3. Fake Planner/Loader/Executor 연결
4. Timeout과 Cancellation
5. 역순 Rollback
6. Drain/Unload
7. Idempotent Load
8. Revision Replace

## 완료 기준

- [ ] 허용되지 않은 상태 전이를 거부한다.
- [ ] Loader 성공만으로 Ready가 되지 않는다.
- [ ] Warmup 성공 후에만 Ready가 된다.
- [ ] 각 실패 단계에서 이미 생성된 Resource를 정리한다.
- [ ] 동일 Load 요청이 중복 Resource를 만들지 않는다.
- [ ] Drain 이후 신규 요청을 거부한다.
- [ ] 강제 Unload와 정상 Unload가 구분된다.
- [ ] 상태 Event 순서를 통합 테스트로 검증한다.

