if status is-interactive

    # activate.fish otherwise replaces fish_prompt with a wrapper that prefixes
    # "($VIRTUAL_ENV_PROMPT) ". fish_prompt shows the venv via its own icon instead.
    set -gx VIRTUAL_ENV_DISABLE_PROMPT 1

    function __auto_venv_walk
        set -l current_venv $VIRTUAL_ENV
        set -l check_dir $PWD
        set -l __venv_names .venv venv env

        while true
            for vp in $__venv_names
                if test -d "$check_dir/$vp"
                    set -l venv_path "$check_dir/$vp"
                    set -l activate_script "$venv_path/bin/activate.fish"

                    # uv symlinks .venv into its cache, and activate.fish exports the resolved path.
                    if test -f "$activate_script"; and begin; not functions -q deactivate; or test "$(path resolve -- $current_venv)" != "$(path resolve -- $venv_path)"; or not contains -- "$current_venv/bin" $PATH; end
                        # An inherited $VIRTUAL_ENV arrives without the deactivate function.
                        if test -n "$current_venv"; and functions -q deactivate
                            # @fish-lsp-disable-next-line 7001
                            deactivate
                        end

                        # Some activate.fish scripts `cd` into bin/ to resolve VIRTUAL_ENV via `pwd`.
                        # Sourced here, that `cd` leaks into the live shell, so snapshot and restore $PWD.
                        set -l pre_source_pwd $PWD

                        source "$activate_script"

                        if test "$PWD" != "$pre_source_pwd"
                            builtin cd "$pre_source_pwd"
                        end
                    end

                    return
                end
            end

            set -l parent (path dirname -- "$check_dir")

            if test "$parent" = "$HOME"; or test "$check_dir" = /
                break
            end

            set check_dir $parent
        end

        if test -n "$current_venv"; and functions -q deactivate
            # @fish-lsp-disable-next-line 7001
            deactivate
        end
    end

    function __auto_venv --on-variable PWD --on-event fish_prompt
        # Guard against re-entrancy: deactivate/source can mutate state that
        # re-fires the PWD handler before this call returns, blowing the stack.
        # Local, so Ctrl-C mid-walk cannot leave it set; exported, so nested handlers see it.
        if set -q __auto_venv_running
            return
        end
        set -lx __auto_venv_running 1
        __auto_venv_walk
    end
end
