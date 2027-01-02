{
  mkUserModule,
  ai,
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  # The home-manager Codex module merges `settings.mcp_servers` over entries
  # generated from `programs.mcp.servers`, but the merge is shallow per server
  # name, so each entry here must be complete rather than a partial overlay.
  mcpServersAutoApprove = ai.permissions.codex.mcpServers config.programs.mcp.servers;
  configPath = "${config.xdg.configHome}/codex/config.toml";
  homeFileConfigPath = lib.removePrefix config.home.homeDirectory configPath;
in
  mkUserModule {
    name = "codex";
    needs = ["ai"];
    default = false;

    home = lib.mkMerge [
      {programs.codex.enable = lib.mkDefault true;}

      (lib.mkIf config.programs.codex.enable {
        xdg.configFile."codex/themes" = {
          source = "${inputs.foxberry}/themes/codex";
          recursive = true;
        };
        home = {
          activation.codexSettings = lib.hm.dag.entryAfter ["writeBoundary"] ''
            $DRY_RUN_CMD install -Dm600 ${config.home.file."${homeFileConfigPath}".source} ${configPath}
          '';

          # Point the legacy ~/.codex path at the XDG location, which is the single
          # source of truth (config.toml below).
          file = {
            ".codex".source = config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/codex";

            # The module would symlink config.toml read-only into the /nix/store, which
            # prevents Codex from writing at runtime. Disable that and install a writable
            # copy of the module's own generated file instead; this is the single source of
            # truth (so any module-generated plugin/marketplace tables flow through), and
            # each activation overwrites it with declared state.
            "${homeFileConfigPath}".enable = lib.mkForce false;
          };

          packages = with pkgs.llm-agents; [
            codex-acp
          ];
        };

        programs = {
          agent-skills = {
            targets.codex.enable = true;

            sources.codex-autoresearch = {
              input = "codex-autoresearch";
            };

            skills.explicit.codex-autoresearch = {
              from = "codex-autoresearch";
              path = ".";
              agents = ["codex"];
            };
          };

          codex = {
            package = pkgs.llm-agents.codex;

            enableMcpIntegration = true;

            context = ''
              ${builtins.readFile ./shared/AGENTS.md}
              ${ai.rulesMarkdown}
            '';

            settings = {
              analytics.enabled = false;
              approval_policy = "on-request";

              features = {
                hooks = true;
                multi_agent = true;
                tool_search = true;
              };

              feedback.enabled = false;
              hide_agent_reasoning = true;

              hooks = ai.hooks.codex;
              mcp_servers = mcpServersAutoApprove;
              model = "GPT-6.3-Astra";

              model_reasoning_effort = "medium";
              model_reasoning_summary = "none";
              model_verbosity = "low";
              personality = "pragmatic";

              projects = {
                "${config.home.homeDirectory}/dev" = {
                  trust_level = "trusted";
                };
                "${config.xdg.configHome}/nix" = {
                  trust_level = "trusted";
                };
                "${config.xdg.configHome}/nvim" = {
                  trust_level = "trusted";
                };
              };

              sandbox_mode = "workspace-write";
              sandbox_workspace_write = {
                exclude_tmpdir_env_var = false; # Allow $TMPDIR
                exclude_slash_tmp = false;
                network_access = true;
              };

              show_raw_agent_reasoning = false;

              tui.theme = lib.mkIf (config.system.theme != "nord") config.system.theme;
              tui.status_line = [
                "model-with-reasoning"
                "current-dir"
                "context-remaining"
                "context-used"
                "five-hour-limit"
              ];
            };

            # Written to a separate file so Codex's interactively-managed
            # `default.rules` smart-approvals allow-list is left untouched.
            rules.common = ai.permissions.codex.rules.common;
          };
        };
      })
    ];
  }
