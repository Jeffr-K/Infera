default: check

build:
    cargo build --all

check:
    cargo check --all

test:
    cargo test --all

lint:
    cargo clippy --all-targets --all-features -- -D warnings

fmt:
    cargo fmt --all

fmt-check:
    cargo fmt --all --check

deny:
    cargo deny check

ci: fmt-check lint test deny

clean:
    cargo clean

run *args:
    cargo run -p infera-cli -- {{args}}

worker *args:
    cargo run -p infera-worker -- {{args}}
