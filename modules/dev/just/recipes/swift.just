set allow-duplicate-recipes

import "default.just"
import "aliases.just"

[working-directory: justfile_directory()]
build:
    @swift build

[working-directory: justfile_directory()]
release:
    @swift build -c release

[positional-arguments]
[working-directory: justfile_directory()]
test *args:
    swift test "$@"

_swift_sources := if path_exists(justfile_directory() / "Tests") == "true" { "Package.swift Sources Tests" } else { "Package.swift Sources" }

fmt: _swift-fmt

lint: _swift-lint

[working-directory: justfile_directory()]
_swift-fmt:
    @swiftformat {{_swift_sources}}

[working-directory: justfile_directory()]
_swift-lint:
    @swiftformat --lint {{_swift_sources}}

[working-directory: justfile_directory()]
run:
    @swift run

[working-directory: justfile_directory()]
clean:
    @swift package clean
