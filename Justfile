# nix shell nixpkgs#just nixpkgs#nh
# just switch

export NIXPKGS_ALLOW_UNFREE := "1"
export NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM := "1"
export NH_PRESERVE_ENV := "1"

# Boehm GC grows the heap in small steps; starting larger cuts ~15% eval CPU.
# Capped at a quarter of RAM: zap (2G RAM) can't start Lix with a 4G heap.
export GC_INITIAL_HEAP_SIZE := `if [ -r /proc/meminfo ]; then kb=$(awk '/MemTotal/ {print $2}' /proc/meminfo); else kb=$(( $(sysctl -n hw.memsize) / 1024 )); fi; q=$((kb / 4)); echo "$((q < 4194304 ? q : 4194304))K"`

#

NH := if `command -v nh 2>/dev/null || true` != "" { "nh" } else { "nix run nixpkgs#nh --" }
SM := if `command -v system-manager 2>/dev/null || true` != "" { "system-manager" } else { "nix run nixpkgs#system-manager --" }
NH_ARGS := "--keep-going"
NH_CLEAN_ARGS := "clean all --optimise --keep-one --cross-filesystems"
USER_HOME := home_directory()

import "modules/dev/just/recipes/aliases.just"

import "modules/dev/just/recipes/default.just"

# Install Nix using the Determinate Systems installer
[group('nix')]
install-determinate:
    curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install

# Install Lix (Nix fork)
[group('nix')]
install-lix:
    curl -sSf -L https://install.lix.systems/lix | sh -s -- install

# https://github.com/maximbaz/dotfiles/blob/cafb7a9f773fc8297b97f64fefe1c97b2efb58f0/justfile#L13
# https://github.com/yonzilch/yonos/blob/5736df79d4f045bc518c99cd4b10fb5cddb264dd/Justfile#L75

# Build Darwin or Linux configuration
[group('desktop')]
[linux]
system +args="":
    @{{ SM }} \
        --nix-option "extra-experimental-features" "nix-command flakes" \
        --nix-option "accept-flake-config" "true" \
        --nix-option "trusted-users" "dsully" \
        --nix-option "warn-dirty" "false" \
        switch --flake . --sudo {{ args }}
    @/bin/rm -f result

[macos]
system +args="":
    @{{ NH }} darwin switch {{ NH_ARGS }} . {{ args }} -- --no-warn-dirty

# Build a host's system configuration locally and deploy it over SSH
[group('remote')]
[linux]
deploy host +args="":
    #!/usr/bin/env bash
    set -euo pipefail

    # A MagicDNS miss falls through to the *.sully.org wildcard, which is zap.
    actual=$(ssh -o BatchMode=yes root@{{ host }} hostname)
    [[ "$actual" == "{{ host }}" ]] || { echo "root@{{ host }} is '$actual', refusing to deploy" >&2; exit 1; }

    {{ SM }} \
        --nix-option "extra-experimental-features" "nix-command flakes" \
        --nix-option "accept-flake-config" "true" \
        --nix-option "warn-dirty" "false" \
        switch --flake .#{{ host }} --target-host root@{{ host }} {{ args }}

[group('remote')]
[linux]
deploy-ca +args="": (deploy "ca" args)

[group('remote')]
[linux]
deploy-tnt +args="": (deploy "tnt" args)

# Switch Home Manager Configuration
[group('desktop')]
switch +args="":
    #!/usr/bin/env bash
    set -euo pipefail

    extra_args=""
    nix_args=""

    if [[ "$(hostname)" == "server" ]]; then
        extra_args="--impure"
        nix_args="--refresh"
    fi
    {{ NH }} home switch {{ NH_ARGS }} --backup-extension bak . $extra_args {{ args }} -- --substitute --no-warn-dirty $nix_args

# Switch root's Home Manager configuration (root@<host>, see extraHomeUsers)
[group('desktop')]
[linux]
switch-root +args="":
    #!/usr/bin/env bash
    set -euo pipefail

    # Build as the invoking user: evaluation fetches private repos with their SSH key,
    # which root does not have. Only the activation runs as root.
    extra_args=""
    if [[ "$(hostname)" == "server" ]]; then
        extra_args="--impure --refresh"
    fi

    out=$(nix build --no-link --print-out-paths --no-warn-dirty $extra_args {{ args }} ".#homeConfigurations.\"root@$(hostname)\".activationPackage")
    sudo -H env PATH="$(dirname "$(command -v nix-env)"):/usr/bin:/bin" HOME_MANAGER_BACKUP_EXT=bak "$out/activate" --driver-version 1

# Update all the tack pins
[group('nix')]
up:
    @tack update

# List packages not run in DAYS (from the exec-log daemon)
[group('nix')]
unused days="90":
    @nix-unused {{ days }}

# List all generations of the system profile
[group('nix')]
history:
    @nix profile history

# Open a nix shell with the flake
[group('nix')]
repl:
    @nix repl -f flake:nixpkgs

# Garbage collect all unused nix store entries

alias clean := gc

[group('nix')]
[linux]
gc:
    #!/usr/bin/env bash
    set -euo pipefail

    if [ -L /etc/nix ]; then
        echo "/etc/nix is a stale system-manager symlink; cleaning could delete nix.conf." >&2
        echo "Fix: sudo rm /etc/nix /etc/.system-manager-static && just system" >&2
        exit 1
    fi

    nh=$(realpath "{{ USER_HOME }}/.local/state/nix/profile/bin/nh")

    # `nh clean all` does not look inside system-manager-profiles.
    sudo --preserve-env=HOME "$nh" clean profile /nix/var/nix/profiles/system-manager-profiles/system-manager --no-gc
    sudo --preserve-env=HOME "$nh" {{ NH_CLEAN_ARGS }}

[group('nix')]
[macos]
gc:
    @{{ NH }} {{ NH_CLEAN_ARGS }}

[group('nix')]
fmt:
    @alejandra --exclude ./.tack .
    @deadnix --exclude .tack/default.nix -- .
    @statix check --ignore '.tack/*'
    @rumdl fmt .
    @oxfmt dotfiles/pi/extensions
    @oxlint dotfiles/pi/extensions
    @if command -v swift >/dev/null; then swift format --in-place --recursive modules; fi

[group('nix')]
lint:
    @alejandra --check --exclude ./.tack .
    @deadnix --fail --exclude .tack/default.nix -- .
    @statix check --ignore '.tack/*'
    @rumdl check .
    @oxfmt --check dotfiles/pi/extensions
    @oxlint dotfiles/pi/extensions
    @if command -v swift >/dev/null; then swift format lint --strict --recursive modules; fi

# Fetch a source using nix-init (via nurl)

# Usage: just init-from-url https://github.com/anistark/feluda
[group('nix')]
init-from-url URL *args:
    #!/usr/bin/env bash
    set -euo pipefail

    # Extract the last path component from the URL
    LAST_COMPONENT=$(echo "{{ URL }}" | sed -E 's|.*/([^/]+)/?$|\1|')

    # Remove any trailing .git if present
    LAST_COMPONENT=${LAST_COMPONENT%.git}

    # Create the output filename
    OUTPUT_FILE=packages/"${LAST_COMPONENT}.nix"

    # Run nix-init with the specified parameters
    nix-package-add {{ args }} "{{ URL }}"

# List packages/ entries nothing in the config references
[group('nix')]
unused-packages:
    @scripts/unused-packages.fish

# https://github.com/stefanzweifel/git-auto-commit-action

[group('git')]
commit:
    @git commit -m "chore: update lockfile and versions"

# Regenerate the Rex Lua types from the running Rex app
[group('nix')]
[macos]
rex-types *args:
    uv run rex-types {{ args }}
    git add --intent-to-add modules/dev/rex/types
    git diff --stat -- modules/dev/rex/types

# Build all nix packages and push to cachix
[group('cachix')]
push-cache:
    #!/usr/bin/env bash

    set -euo pipefail

    system=$(nix eval --raw --impure --expr builtins.currentSystem)
    mapfile -t targets < <(nix eval --json ".#packages.$system" --apply builtins.attrNames | jq -r '.[] | ".#" + .')

    nix build --no-link --print-out-paths "${targets[@]}" | nix-cache-push dsully
