# POC-001 — Native GGUF Reader

## 1. 목적

첫 번째 구현은 외부 추론 런타임을 호출하지 않고 Infera가 GGUF 파일 구조를 직접
해석하는 것이다.

```text
GGUF file
  → header
  → metadata key/value
  → tensor directory
  → aligned tensor data offset
```

이 단계는 추론 구현이 아니다. 정확한 모델 로더를 만들기 위한 첫 번째 기반이다.
llama.cpp, Ollama, ONNX Runtime은 실행 의존성으로 사용하지 않는다.

## 2. 범위

### 포함

- GGUF magic `GGUF`
- GGUF version 2와 3
- little-endian 정수와 실수
- metadata scalar 12종
- string
- 동종 metadata array와 중첩 array 거부
- tensor name, dimensions, GGML type number, relative offset
- `general.alignment`, 기본값 32
- 정렬된 tensor data 시작 위치와 절대 offset 계산
- 손상되거나 과도한 입력을 구조화된 오류로 반환
- 합성 fixture와 실제 Qwen GGUF로 검증

### 제외

- GGUF v1
- big-endian GGUF
- tensor payload 역양자화
- `mmap`
- shard 결합
- tokenizer
- 계산 그래프와 kernel
- text generation

## 3. 배치

포맷 해석은 Engine 프로세스의 책임이 아니므로 별도 crate로 둔다.

```text
crates/
└── gguf/
    ├── src/lib.rs
    └── tests/

processes/
└── engine/
    └── GGUF reader를 사용하는 프로세스 경계
```

`crates/gguf`는 I/O와 바이너리 포맷만 알고 모델 architecture나 Qwen tensor 의미를
알지 않는다.

## 4. 파일 해석 규칙

GGUF v2/v3의 선두 구조:

```text
magic:          [u8; 4]
version:        u32
tensor_count:   u64
metadata_count: u64
metadata[]
tensor_info[]
padding
tensor_data
```

문자열은 `u64 length` 뒤에 UTF-8 byte가 이어진다. metadata entry는 key string,
`u32 value_type`, value 순서다. array는 `u32 element_type`, `u64 length`,
element sequence 순서다.

tensor info:

```text
name:           string
dimension_count:u32
dimensions:     u64[dimension_count]
ggml_type:      u32
offset:         u64
```

tensor의 절대 payload 위치는 다음과 같다.

```text
absolute_offset = tensor_data_offset + tensor.relative_offset
```

`tensor_data_offset`은 tensor directory가 끝난 위치를 `general.alignment` 배수로
올림한 값이다.

## 5. 공개 API

```rust
pub struct GgufFile {
    pub version: u32,
    pub metadata: BTreeMap<String, Value>,
    pub tensors: Vec<TensorInfo>,
    pub alignment: u64,
    pub tensor_data_offset: u64,
}

impl GgufFile {
    pub fn read(reader: impl Read + Seek) -> Result<Self, Error>;
    pub fn open(path: impl AsRef<Path>) -> Result<Self, Error>;
}
```

`Value`는 원본 metadata type을 보존한다. 알 수 없는 value type을 임의로
건너뛰지 않는다. 크기를 알 수 없기 때문에 즉시 오류를 반환한다.

## 6. 안전 한계

파일 내부 count와 length를 그대로 allocation 크기로 신뢰하지 않는다.

- metadata 최대 개수: 1,000,000
- tensor 최대 개수: 1,000,000
- string 최대 길이: 256 MiB
- array 최대 원소 수: 100,000,000
- tensor 최대 rank: 16
- 모든 덧셈과 정렬 계산은 checked arithmetic
- offset은 실제 파일 길이를 넘을 수 없음
- 중복 metadata key와 tensor name은 오류

한계 값은 parser DoS와 정수 overflow를 막기 위한 구현 정책이며 GGUF 포맷 자체의
한계가 아니다.

## 7. 오류 모델

최소 오류 분류:

- I/O
- 잘못된 magic
- 지원하지 않는 version
- 알 수 없는 metadata type
- 유효하지 않은 UTF-8
- 중첩 array
- count/length/rank 한도 초과
- 중복 key 또는 tensor
- 잘못된 alignment
- arithmetic overflow
- truncated file
- tensor offset이 파일 밖을 가리킴

panic으로 손상 파일을 처리하지 않는다.

## 8. 테스트 계획

### 단위 테스트

1. metadata와 tensor 하나가 있는 최소 GGUF v3
2. 기본 alignment 32
3. `general.alignment` override
4. scalar/string/array 해석
5. 잘못된 magic
6. 지원하지 않는 version
7. truncated input
8. 중복 metadata key
9. 중첩 array 거부
10. tensor payload 범위 검증

### 실제 모델 smoke test

Qwen2.5-0.5B-Instruct `Q4_K_M` 파일에서 다음을 확인한다.

- version 3
- `general.architecture == "qwen2"`
- metadata와 tensor가 0개보다 많음
- 모든 tensor 절대 offset이 파일 범위 안

실제 모델 파일은 저장소에 포함하지 않는다. 환경변수로 opt-in 통합 테스트를
실행한다.

```text
INFERA_GGUF_FIXTURE=/absolute/path/model.gguf cargo test -p infera-gguf --test real_model
```

## 9. 완료 기준

- 외부 모델 런타임 의존성 없음
- `cargo test -p infera-gguf` 통과
- 실제 Qwen GGUF smoke test 통과
- `cargo clippy -p infera-gguf --all-targets -- -D warnings` 통과
- 아래 결과와 보완점 절을 실제 결과로 갱신

## 10. 구현 결과 및 보완점

구현 후 작성한다.
