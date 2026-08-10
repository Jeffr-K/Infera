# Planner

## 목적

Planner는 ModelSpec, Deployment 정책, Hardware와 Driver Capability를 조합해
재현 가능한 실행 계획을 만든다.

```text
ModelSpec
+ DeploymentSpec
+ HardwareProfile
+ DriverCapabilities
+ ResourceSnapshot
  → ExecutionPlan
```

Planner는 모델을 Load하거나 요청을 실행하지 않는다. 무엇을 어떻게 사용할지
결정하고 그 이유를 설명한다.

## 선행 문서

- [c.deployment-manager.md](c.deployment-manager.md)

## 책임

- Workload와 Artifact 호환성 확인
- Driver 후보 생성과 선택
- Device 및 Device Group 선택
- dtype, Quantization과 Parallelism 결정
- Memory 요구량 추정
- Cache 및 Runtime 정책 선택
- Batch/Context 상한 결정
- 선택 이유와 탈락 이유 기록
- 안정적인 Plan Digest 생성

## 비책임

- 실제 Device Memory 예약
- Weight Load
- Driver 실행
- Cluster 전역 Placement
- 요청별 Batch 구성

## 입력

```text
PlanningInput
├── model_spec
├── deployment_policy
├── hardware_profile
├── resource_snapshot
├── driver_descriptions
└── host_constraints
```

## 출력

```text
ExecutionPlan
├── plan_version
├── model_revision
├── workload
├── selected_driver
├── device_plan
├── load_plan
├── execution_limits
├── memory_plan
├── cache_policy
├── rejected_candidates
└── plan_digest
```

## 선택 원칙

1. 정확성과 Capability 충족
2. Hard Resource Constraint 충족
3. 보안 및 배포 정책 충족
4. 안정성
5. 성능
6. 비용과 Energy

성능이 빠르더라도 필수 Capability를 조용히 무시하는 후보는 선택하지 않는다.

## 설명 가능한 계획

```text
selected: llamacpp-metal
reason:
  - GGUF 지원
  - Apple Metal 지원
  - 8 GiB Memory Budget 충족

rejected:
  onnx:
    - GGUF 미지원
  remote-vllm:
    - local_only 정책 위반
```

## 결정성

동일한 입력 Snapshot과 Planner Version은 동일한 Plan을 만들어야 한다. 동적 부하를
반영해야 한다면 Snapshot ID와 작성 시각을 Plan에 포함한다.

## Fallback

Fallback은 실패를 숨기는 자동 Downgrade가 아니다.

- 같은 Capability를 충족하는 후보만 사용한다.
- Precision이나 Context 감소는 사용자 정책이 허용할 때만 수행한다.
- 실제 선택된 Plan을 응답과 관측 정보에 남긴다.

## 구현 단계

1. Plan Schema와 Digest
2. 규칙 기반 Fake Driver 선택
3. Format/Workload Capability 필터
4. Device Constraint
5. Memory Plan 연동
6. 후보 Score와 이유
7. Hardware Profile별 Golden Test

## 완료 기준

- [ ] 같은 입력은 같은 Plan Digest를 생성한다.
- [ ] 지원하지 않는 Capability를 명시적으로 거절한다.
- [ ] 선택 및 탈락 이유가 모두 남는다.
- [ ] Resource Hard Limit을 넘는 Plan을 만들지 않는다.
- [ ] LLM이 아닌 Workload도 같은 Planner 계약을 사용한다.
- [ ] 실제 Hardware 없이 Fixture 기반 테스트가 가능하다.

