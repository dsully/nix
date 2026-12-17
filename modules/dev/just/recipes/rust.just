import "rust-checks.just"

[working-directory: justfile_directory()]
build:
    @cargo build --all

[working-directory: justfile_directory()]
cargo-check:
    @cargo check --all

[working-directory: justfile_directory()]
test:
    @cargo test --all
