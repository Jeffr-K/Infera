# Engine Service

## 목적

Engine Service는 Engine 프로세스의 외부 통신 경계다. Wire 메시지를 내부 명령으로
변환하고 Deployment Manager, Local Scheduler와 Health 구성 요소에 전달한다.

## 선행 문서

- [c.deployment-manager.md](c.deployment-manager.md)
- [f.local-scheduler.md](f.local-scheduler.md)
- [h.driver-registry.md](h.driver-registry.md)

## 책임

- Transport Listener/Client 연결
- Handshake와 Protocol Version 협상
- Host/Engine identity
- Request correlation
- Load/Unload 명령 전달
- Execute/Cancel 전달
- Output와 상태 Event Streaming
- Health, Readiness와 Stats
- Graceful Shutdown
- Frame 크기, Timeout과 연결 제한

## 비책임

- HTTP/OpenAI API
- 사용자 인증의 Source of Truth
- Load/Execution 정책
- Driver 선택
- Model Artifact 다운로드

## 메시지

### Lifecycle

```text
Hello
HelloAck
DescribeCapabilities
Health
Shutdown
ShutdownAck
Error
```

### Deployment

```text
LoadDeployment
LoadProgress
DeploymentReady
DrainDeployment
UnloadDeployment
DeploymentStatus
```

### Execution

```text
Execute
Cancel
OutputChunk
Completed
Usage
EngineStats
```

## Envelope

```text
protocol_version
message_id
correlation_id
engine_id
deployment_id
message_type
payload
```

Protocol Version mismatch와 알 수 없는 Message Type을 명시적 오류로 처리한다.

## Transport

```text
Local:
  Unix Domain Socket
  Windows Named Pipe

Production:
  authenticated RPC/mTLS
```

Transport와 Codec을 분리해 메시지 계약이 특정 Socket이나 Serialization 형식에
종속되지 않게 한다.

## 보안

- Local Runtime Directory는 사용자 전용 권한
- 일회성 Bootstrap identity
- Production Workload identity
- 최대 Frame 크기
- Load 경로와 Option 검증
- Secret 및 Payload 본문 로그 금지
- 연결별 Rate/Concurrency Limit

## 구현 단계

1. Unix Socket과 Framing
2. Hello/Health/Shutdown
3. Deployment 메시지
4. Execute/Cancel
5. Streaming과 Backpressure
6. Named Pipe
7. Production Transport

## 완료 기준

- [ ] Version mismatch를 탐지한다.
- [ ] 요청과 응답이 Message ID로 연결된다.
- [ ] 최대 Frame 크기를 강제한다.
- [ ] 느린 Consumer가 Memory를 무제한 사용하지 않는다.
- [ ] 연결 종료 시 진행 Operation의 정책이 명확하다.
- [ ] Engine Crash가 Host를 종료시키지 않는다.
- [ ] Local 통합 테스트가 GPU 없이 실행된다.

