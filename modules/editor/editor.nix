{
  config,
  inputs,
  lib,
  mkUserModule,
  my,
  pkgs,
  ...
}: let
  yamlFormat = pkgs.formats.yaml {};
in
  mkUserModule {
    name = "editor";

    home = {
      home = {
        activation.neovim = inputs.home-manager.lib.hm.dag.entryAfter ["writeBoundary" "installPackages"] ''
          if ! [ -d "$HOME/.config/nvim" ]; then
              ${lib.getExe pkgs.git} clone git@github.com:${config.system.userName}/nvim.git ~/.config/nvim
          fi
        '';

        # Live-symlinked so Neovim's `zg` can add words without a rebuild.
        file.".typos.toml".source = config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.dir}/typos/typos.toml";

        packages = with pkgs;
          [
            commitlint-rs
            crates-lsp
            emmylua-ls
            emmylua-check
            fish-lsp
            gofumpt
            gopls
            jinja-lsp
            just-lsp
            mbake
            nil
            oxfmt
            oxlint
            pyrefly
            revive
            ruff
            rumdl
            stylelint
            stylua
            superhtml
            tombi
            tree-sitter
            ts_query_ls
            ty
            typescript
            typos
            typos-lsp
            vimdoc-language-server
            yaml-language-server
            yamllint
          ]
          ++ lib.optionals stdenv.hostPlatform.isDarwin [
            swiftlint
          ]
          ++ lib.optionals stdenv.hostPlatform.isLinux [
            docker-compose-language-service
            dockerfile-language-server
          ]
          ++ (with my.pkgs; [
            csskit
            json-lsp
            neovim
            rust-markdown-lsp-server
            shell-lsp
            version-lsp
          ]);
      };

      programs.uv.tool.packages = [
        "pyproject-fmt"
        "pytest-language-server"
        "python-code-splitter"
      ];

      xdg.configFile = {
        "clangd/config.yaml".source = yamlFormat.generate "clangd-config" {
          CompileFlags = {
            Add = ["-xc++" "-Wall"];
            Remove = [];
            Compiler = "clang++";
          };

          Diagnostics = {
            ClangTidy = {
              Add = [
                "bugprone-*"
                "performance-*"
                "portability-*"
                "readability-*"
                "google-*"
                "misc-*"
                "modernize-*"
              ];
              Remove = "modernize-use-trailing-return-type";
              CheckOptions = {
                "readability-identifier-naming.VariableCase" = "CamelCase";
              };
            };
            UnusedIncludes = "Strict";
          };

          Completion.AllScopes = true;
          Hover.ShowAKA = true;

          InlayHints = {
            Designators = true;
            Enabled = true;
            ParameterNames = true;
            DeducedTypes = true;
          };

          Index.StandardLibrary = "Yes";
        };
      };
    };
  }
