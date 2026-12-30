import "swift.just"

export DEVELOPER_DIR := env("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")
executable := app
# Set to "" for an app that needs no entitlements.
entitlements := "Bundle" / (executable + ".entitlements")
codesign_flags := "--options runtime --timestamp"
_bundle_path := justfile_directory() / "build" / (app + ".app")
_installed := "/Applications" / (app + ".app")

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
    @codesign --force {{codesign_flags}} {{if entitlements == "" { "" } else { "--entitlements " + quote(entitlements) } }} --sign "$XCODE_SIGN_IDENTITY" {{quote(_bundle_path)}}
    @codesign --verify --deep --strict --verbose=1 {{quote(_bundle_path)}}

_assemble config: _validate
    @rm -rf {{quote(_bundle_path)}}
    @mkdir -p {{quote(_bundle_path)}}/Contents/MacOS {{quote(_bundle_path)}}/Contents/Resources
    @cp {{quote(_xcode_products / capitalize(config) / executable)}} {{quote(_bundle_path)}}/Contents/MacOS/
    @cp Bundle/Info.plist {{quote(_bundle_path)}}/Contents/

_resources config:

open: bundle
    @open {{quote(_bundle_path)}}

install: bundle _install

install-debug: bundle-debug _install

_install: _validate
    @test -x {{quote(_bundle_path)}}/Contents/MacOS/{{quote(executable)}}
    @# `open` only activates a running instance, which keeps executing the old binary.
    @osascript -e 'if application "{{app}}" is running then tell application "{{app}}" to quit' -e 'repeat while application "{{app}}" is running' -e 'delay 0.1' -e 'end repeat'
    @rm -rf {{quote(_installed)}}
    @ditto {{quote(_bundle_path)}} {{quote(_installed)}}
    @open {{quote(_installed)}}

clean:
    @swift package clean
    @rm -rf build
