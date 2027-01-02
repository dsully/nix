function glr -d "git sync: pull, then fast-forward or rebase the other branches."
    set -l root (command git rev-parse --show-toplevel)
    or return

    # heel never changes a current branch that has diverged from its upstream.
    if command git rev-parse --quiet --verify '@{upstream}' >/dev/null
        command git -c gc.autoDetach=false pull --rebase --autostash
        or return
    end

    heel rebase --all $root
end
