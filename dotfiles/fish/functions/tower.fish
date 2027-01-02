function tower -d "Open Tower for directory (default: Git root)"
    set -l paths $argv
    set -q paths[1]; or set paths (git rev-parse --show-toplevel)

    if test (uname) = Linux
        # The Mac mounts this host's /home and /bits under /Volumes; RexOpen.app opens the URL in Tower.
        rex-open rex-nvim://tower/Volumes(path resolve -- $paths | string escape --style=url)
        return
    end

    command "$HOMEBREW_PREFIX/bin/gittower" --new-window $paths
end
