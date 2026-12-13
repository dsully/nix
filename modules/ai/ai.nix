{
  mkUserModule,
  config,
  lib,
  my,
  pkgs,
  ...
}: let
  ai = import ./shared/registry.nix {inherit config lib my pkgs;};
in
  mkUserModule {
    name = "ai";

    homeOptions.programs.ai.hooks = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.attrs);
      default = {};
      description = "Hook groups per event, appended to the built-in ones in shared/hooks.nix. Hooks carry `name`, `command`, `targets` and optional `timeout`.";
    };

    # Default tool set; a host turns one off with `<tool>.enable = false`.
    requires = [
      "ccstatusline"
      "claude-code"
      "mcp-mux"
      "skills"
    ];

    home = {
      _module.args = {
        inherit ai;
      };

      home = {
        packages =
          (
            with pkgs.llm-agents;
              lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
                agent-browser
              ]
          )
          ++ (with my.pkgs; [
            filesnap
            git-remote-mcp
            just-mcp
            mcp-mux
            mcp-server-git-rs
            mcptools
          ]);

        sessionVariables = {
          FILESNAP_BIN = lib.getExe my.pkgs.filesnap;
        };
      };

      programs = {
        mcp = {
          enable = true;
          servers = ai.mcpServers;
        };
      };
    };
  }
