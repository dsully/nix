set allow-duplicate-recipes
set allow-duplicate-variables

import "default.just"
import "aliases.just"

executable := file_name(justfile_directory())
scheme := executable
xcode_flags := ""
_xcode_products := ".build/xcode/Build/Products"
_debug := _xcode_products / "Debug"
_release := _xcode_products / "Release"

build: (_xcode "Debug")

release: (_xcode "Release")

[working-directory: justfile_directory()]
_xcode config:
    @xcodebuild build -scheme {{quote(scheme)}} -configuration {{quote(config)}} \
        -destination "platform=macOS,arch=$(uname -m),variant=macos" \
        -derivedDataPath .build/xcode -skipPackageUpdates \
        CLANG_ENABLE_CODE_COVERAGE=NO CLANG_COVERAGE_MAPPING=NO \
        {{if path_exists(justfile_directory() / "Package.resolved") == "true" { "-onlyUsePackageVersionsFromResolvedFile" } else { "" } }} \
        {{xcode_flags}} \
        CLANG_ENABLE_COMPILE_CACHE=YES SWIFT_ENABLE_COMPILE_CACHE=YES \
        CLANG_ENABLE_PREFIX_MAPPING=YES CLANG_ENABLE_PROJECT_PREFIX_MAPPING=YES \
        SWIFT_ENABLE_PREFIX_MAPPING=YES SWIFT_ENABLE_PROJECT_PREFIX_MAPPING=YES \
        COMPILATION_CACHE_ENABLE_CACHING=YES \
        COMPILATION_CACHE_CAS_PATH="${XDG_CACHE_HOME:-$HOME/.cache}/xcode/compilation-cache" \
        COMPILER_INDEX_STORE_ENABLE=NO SWIFT_COMPILATION_MODE=singlefile \
        SWIFT_WHOLE_MODULE_OPTIMIZATION=NO \
        {{if config == "Release" { "SWIFT_OPTIMIZATION_LEVEL=-O DEBUG_INFORMATION_FORMAT=dwarf SWIFT_DEBUG_INFORMATION_FORMAT=dwarf COPY_PHASE_STRIP=NO STRIP_INSTALLED_PRODUCT=NO" } else { "SWIFT_OPTIMIZATION_LEVEL=-Onone" } }}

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
run: build
    @{{quote(_debug / executable)}}

[working-directory: justfile_directory()]
clean:
    @swift package clean
