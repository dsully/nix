{
  mkUserModule,
  config,
  lib,
  my,
  pkgs,
  ...
}: let
  c = config.colors;
  inherit (config.colors) noHash;
in
  mkUserModule {
    name = "fish";

    homeOptions.fishSecrets = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      description = "Additional fish secret references (NAME = op:// reference) merged into fish/secrets.yaml.";
    };

    home = {
      home = {
        activation = {
          opahRefresh =
            lib.hm.dag.entryAfter ["writeBoundary"]
            # bash
            ''
              config_file="${config.xdg.configHome}/fish/secrets.yaml"
              cache_file="${config.xdg.cacheHome}/fish/opah/secrets.fish"

              if [ ! -f "$cache_file" ] || [ "$config_file" -nt "$cache_file" ]; then
                ${lib.getExe pkgs.fish} -c "_opah_load --force" || true
              fi
            '';

          # Wakes running shells' __hm_sess_vars_reload (dotfiles/fish/conf.d/01-hm-session-reload.fish).
          hmSessionReload =
            lib.hm.dag.entryAfter ["installPackages" "linkGeneration"]
            # bash
            ''
              run ${lib.getExe pkgs.fish} -c 'set -U __hm_sess_vars_gen (path resolve $argv[1])' \
                ${config.home.profileDirectory}/etc/profile.d/hm-session-vars.fish || true
            '';
        };

        packages = [
          my.pkgs.fish-session
        ];

        sessionVariables = {
          EDITOR = "nvim";
          VISUAL = "nvim";

          TREE_SITTER_DIR = "${config.xdg.configHome}/tree-sitter";

          # JavaScript
          NODE_REPL_HISTORY = "/dev/null";
          NO_UPDATE_NOTIFIER = "1";
        };
      };

      programs.fish = {
        enable = true;

        # Magic enter functions: https://kau.sh/blog/magic-enter-shell/
        interactiveShellInit =
          # fish
          ''
            # Override plugin-git abbreviations that map to git-* wrappers.
            abbr --erase gbd 2>/dev/null
            abbr --erase glr 2>/dev/null

            function __magic_enter
                set -l cmd (commandline)
                commandline -f repaint

                if test -z "$cmd"
                    commandline -r ($argv[1])
                    commandline -f suppress-autosuggestion
                end

                commandline -f execute
            end

            set -l magic_bindings \
                'comma,f,e' ',fe' \
                'comma,f,f' ',ff' \
                'comma,f,g' ',fg' \
                'comma,f,i' ',fi' \
                'comma,f,j' ',fj' \
                'comma,f,k' ',fk' \
                'comma,f,p' ',fp' \
                'comma,f,s' ',fs' \
                'comma,f,r' ',fr' ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin}

            for i in (seq 1 2 (count $magic_bindings))
                set -l key $magic_bindings[$i]
                set -l command $magic_bindings[(math $i + 1)]

                set -l func_name "__magic_enter_"(string replace -a ',' '_' $key)

                eval "function $func_name; __magic_enter '$command'; end"

                bind $key $func_name
            end

          ''
          + lib.optionalString pkgs.stdenv.hostPlatform.isDarwin
          # fish
          ''
            ulimit -n unlimited
          '';

        plugins = [
          {
            name = "plugin-git";
            inherit (pkgs.fishPlugins.plugin-git) src;
          }
          {
            name = "opah";
            src = pkgs.fetchFromGitHub {
              owner = "tbcrawford";
              repo = "opah.fish";
              rev = "fe12435c8ed1b39f4d667aec142a35bb5fbd4df7";
              hash = "sha256-SLtg5HA/ZSBhzbCEqmsMvvLrjk6FE1YbsDGeRVBuwag=";
            };
          }
        ];

        functions = {
          cat = {
            wraps = "bat";
            description = "Use bat instead of cat";
            body =
              # fish
              ''
                # If no arguments are given, read from stdin.
                if isatty stdin; and not set -q argv[1]
                    command cat -
                    return
                end

                set -f image_extensions png jpg jpeg gif bmp tiff webp
                set -f markdown_extensions md markdown mkd

                # Escape --version and similar.
                set -f ext (string split "." -- $argv[1])[-1]

                if contains $ext $markdown_extensions;
                    ${lib.getExe my.pkgs.mddog} $argv[1]

                else if contains $ext $image_extensions;
                    ${lib.getExe pkgs.viu} $argv

                else
                    ${lib.getExe pkgs.bat} $argv
                end
              '';
          };

          x = {
            description = "Extract archives";
            body =
              # fish
              ''
                set -l file $argv[1]

                if not test -f "$file"
                    echo "Usage: x <file>"
                    return 1
                end

                switch "$file"
                    case '*.tar' '*.tar.*' '*.tbz2' '*.tgz' '*.txz'
                        ${lib.getExe pkgs.gnutar} xvf $file
                    case '*.bz2' '*.gz' '*.zip' '*.rar' '*.7z' '*.xz'
                        ${lib.getExe pkgs.p7zip} x $file
                    case '*'
                        echo "'$file' cannot be extracted via x()"
                        return 1
                end
              '';
          };
        };

        shellAbbrs =
          {
            dc = "cd";
            fgfg = "fg";
            gs = "git st";
            lf = "pytest --lf";
            pt = "pytest";
            mkdir = "mkdir -p";

            vi = "nvim";
            vim = "nvim";
            view = "nvim -R";
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            ldd = "otool -L";
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            sc = "sudo systemctl";
            uc = "systemctl --user";
            sj = "journalctl --all --follow --unit";
            uj = "journalctl --all --follow --user-unit";
          };

        shellInit =
          # fish
          ''
            set -g HOSTNAME ${config.system.hostName}
            set -g OS ${
              if pkgs.stdenv.hostPlatform.isDarwin
              then "Darwin"
              else "Linux"
            }
            set -g fish_greeting ""

            fish_config theme choose Nordish
          ''
          + lib.optionalString pkgs.stdenv.hostPlatform.isDarwin
          # fish
          ''
            # macOS keeps section 2/3 man pages in the Xcode/CLT SDK only.
            # Apple's /usr/bin/man adds these via xcode-select; man-db does not.
            # Trailing empty entry keeps man-db merging its own config paths.
            if test -x /usr/bin/xcode-select
                set -gx --path MANPATH (/usr/bin/xcode-select --show-manpaths 2>/dev/null) $MANPATH ""
            end
          '';
      };

      xdg.configFile = {
        "fish/completions/rm.fish".source = pkgs.runCommand "rm-completions" {} ''
          ${lib.getExe pkgs.rip2} completions fish | ${lib.getExe pkgs.gnused} 's/complete -c rip/complete -c rm/g' > $out
        '';

        "fish/conf.d/pwd.fish".text =
          # fish
          ''
            function __auto_pwd --on-variable PWD
                if test -d "$PWD/.git"
                    ${lib.getExe my.pkgs.devmoji-log}
                end
            end
          '';

        # opah's line parser breaks on the `---` header that pkgs.formats.yaml emits.
        "fish/secrets.yaml".text =
          "secrets:\n"
          + lib.concatLines (lib.mapAttrsToList (name: ref: "  ${name}: \"${ref}\"") ({
              CACHIX_AUTH_TOKEN = "op://Services/Cachix/token";
              GITHUB_TOKEN = "op://Services/GitHub Home/token";
              # OPENAI_API_KEY = "op://Services/OpenAI/token";
            }
            // config.fishSecrets));

        "fish/themes/Nordish.theme".text =
          # fish
          ''
            # Nord Colors / Theme
            #
            # Syntax Highlighting Colors
            fish_color_autosuggestion ${noHash c.blue.base}
            fish_color_cancel -r
            fish_color_command ${noHash c.blue.base}
            fish_color_comment ${noHash c.gray.base}
            fish_color_cwd ${noHash c.green.base}
            fish_color_cwd_root ${noHash c.red.base}
            fish_color_end ${noHash c.cyan.bright}
            fish_color_error ${noHash c.yellow.base}
            fish_color_escape ${noHash c.blue.base}
            fish_color_history_current --bold
            fish_color_host normal
            fish_color_keyword ${noHash c.blue.base}
            fish_color_match --background=${noHash c.blue.bright}
            fish_color_normal normal
            fish_color_operator ${noHash c.blue.bright}
            fish_color_option ${noHash c.blue.base}
            fish_color_param ${noHash c.blue.base}
            fish_color_quote ${noHash c.white.base}
            fish_color_redirection ${noHash c.red.base}
            fish_color_search_match ${noHash c.yellow.base} --background=${noHash c.black.bright}
            fish_color_selection ${noHash c.white.base} --bold --background=${noHash c.black.bright}
            fish_color_user ${noHash c.green.base}
            fish_color_valid_path --underline

            # Completion Pager Colors
            fish_pager_color_completion normal
            fish_pager_color_description ${noHash c.yellow.base}
            fish_pager_color_prefix normal --bold --underline
            fish_pager_color_progress ${noHash c.white.bright} --background=${noHash c.cyan.base}
            fish_pager_color_selected_background --background=${noHash c.black.bright}
          '';
      };
    };
  }
