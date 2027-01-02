import "default.just"
import "aliases.just"

[working-directory: justfile_directory()]
fmt:
    @cargo +nightly fmt --all

[working-directory: justfile_directory()]
format-check:
    @cargo +nightly fmt --all -- --check

[working-directory: justfile_directory()]
lint:
    @cargo clippy --all -- -D clippy::dbg-macro -D warnings
