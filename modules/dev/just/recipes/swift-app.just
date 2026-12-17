set allow-duplicate-variables

import "swift.just"

export DEVELOPER_DIR := env("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")
executable := app
entitlements := "Bundle" / (executable + ".entitlements")
_bundle_path := justfile_directory() / "build" / (app + ".app")
_installed := "/Applications" / (app + ".app")

run:
    @swift run {{quote(executable)}}

bundle: _validate release (_bundle "release")

bundle-debug: _validate build (_bundle "debug")

_validate:
    @: "${XCODE_SIGN_IDENTITY:?Set XCODE_SIGN_IDENTITY to sign the app}"
    @for name in {{quote(app)}} {{quote(executable)}}; do \
        case "$name" in ''|[!a-zA-Z0-9]*|*[!a-zA-Z0-9._\ -]*) \
            echo "Invalid app or executable name: $name" >&2; exit 1;; \
        esac; \
    done
    @test {{quote(_bundle_path)}} = "$PWD/build/"{{quote(app)}}.app
    @test {{quote(_installed)}} = /Applications/{{quote(app)}}.app

_bundle config: (_assemble config) (_resources config)
    @codesign --force --options runtime --timestamp --entitlements {{quote(entitlements)}} --sign "$XCODE_SIGN_IDENTITY" {{quote(_bundle_path)}}
    @codesign --verify --strict --verbose=1 {{quote(_bundle_path)}}

_assemble config: _validate
    @rm -rf {{quote(_bundle_path)}}
    @mkdir -p {{quote(_bundle_path)}}/Contents/MacOS {{quote(_bundle_path)}}/Contents/Resources
    @cp .build/{{config}}/{{quote(executable)}} {{quote(_bundle_path)}}/Contents/MacOS/
    @cp Bundle/Info.plist {{quote(_bundle_path)}}/Contents/

_resources config:

open: bundle
    @open {{quote(_bundle_path)}}

install: bundle _install

install-debug: bundle-debug _install

_install: _validate
    @test -x {{quote(_bundle_path)}}/Contents/MacOS/{{quote(executable)}}
    @osascript -e 'if application "{{app}}" is running then tell application "{{app}}" to quit'
    @rm -rf {{quote(_installed)}}
    @ditto {{quote(_bundle_path)}} {{quote(_installed)}}
    @open {{quote(_installed)}}

clean:
    @swift package clean
    @rm -rf build
