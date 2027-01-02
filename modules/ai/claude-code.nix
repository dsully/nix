{
  mkUserModule,
  ai,
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  lspLanguageIds = {
    bash = {
      ".sh" = "shellscript";
      ".bash" = "shellscript";
    };
    go = {".go" = "go";};
    lua = {".lua" = "lua";};
    nix = {".nix" = "nix";};
    rust = {".rs" = "rust";};
    toml = {".toml" = "toml";};
    typescript = {
      ".ts" = "typescript";
      ".tsx" = "typescriptreact";
      ".js" = "javascript";
      ".jsx" = "javascriptreact";
    };
  };

  claudeCodeLsp =
    lib.mapAttrs (
      name: v:
        {
          inherit (v) command;
          extensionToLanguage = lspLanguageIds.${name};
        }
        // lib.optionalAttrs (v ? args) {inherit (v) args;}
    )
    ai.lsp;

  claudeMcpServers =
    lib.mapAttrs (
      name: server:
        lib.hm.mcp.transformMcpServer {
          inherit server;
          exclude = ["enabled"];
          extraTransforms = [
            lib.hm.mcp.addType
            (lib.hm.mcp.wrapEnvFilesCommand {inherit pkgs name;})
          ];
        }
    )
    (lib.filterAttrs (_: server: server.enabled != false) config.programs.mcp.servers);

  settings = {
    inherit (ai.models.large) model;

    autoUpdates = false;
    effortLevel = "medium";
    enableAllProjectMcpServers = false;
    includeCoAuthoredBy = false;
    # Never commit
    includeGitInstructions = false;
    skipDangerousModePermissionPrompt = true;

    outputStyle = ai.defaultOutputStyle;

    # Keys below are mkDefault, so a downstream flake can override them with a
    # plain assignment.
    enabledPlugins = {
      "context-mode@context-mode" = lib.mkDefault true;
      "ponytail@ponytail" = lib.mkDefault true;
    };

    hooks = lib.mkDefault ai.hooks.claude;

    statusLine = {
      # shortcut: upstream installs only dist/ccstatusline.js, not its chunk files; drop when numtide/llm-agents.nix fixes it.
      command = lib.getExe (pkgs.llm-agents.ccstatusline.overrideAttrs {
        installPhase = ''
          runHook preInstall
          mkdir -p $out/bin $out/lib
          cp -r $src/dist $out/lib/ccstatusline
          chmod +x $out/lib/ccstatusline/ccstatusline.js
          substituteInPlace $out/lib/ccstatusline/ccstatusline.js \
            --replace-quiet "#!/usr/bin/env node" "#!${pkgs.nodejs}/bin/node"
          ln -s $out/lib/ccstatusline/ccstatusline.js $out/bin/ccstatusline
          runHook postInstall
        '';
      });
      padding = 0;
      type = "command";
    };

    permissions = ai.permissions.claude.permissions;

    env = {
      CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
      CLAUDE_CODE_ENABLE_TODO_TOOLS = "1";
      CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1";
      # https://code.claude.com/docs/en/fullscreen
      CLAUDE_CODE_NO_FLICKER = "1";
      DISABLE_AUTOUPDATER = "1";
      DISABLE_BUG_COMMAND = "1";
      DISABLE_ERROR_REPORTING = "1";
      DISABLE_TELEMETRY = "1";
      ENABLE_TOOL_SEARCH = "1";
    };

    skipAutoPermissionPrompt = ai.permissions.claude.skipAutoPermissionPrompt;

    theme =
      if config.system.theme == "nord"
      then "dark"
      else "custom:${config.system.theme}";
  };

  settingsPath = "${config.xdg.configHome}/claude/settings.json";
in
  mkUserModule {
    name = "claude-code";
    needs = ["ai"];
    default = false;

    home = lib.mkMerge [
      {programs.claude-code.enable = lib.mkDefault true;}

      (lib.mkIf config.programs.claude-code.enable {
        xdg.configFile."claude/themes" = {
          source = "${inputs.foxberry}/themes/claude-code";
          recursive = true;
        };
        home = {
          # context-mode npm-installs into its plugin dir (store is read-only), and HM `marketplaces` overwrites settings.extraKnownMarketplaces.
          activation.claudeContextModeMarketplace = lib.hm.dag.entryAfter ["claudeCodeSettings"] ''
            tmp=$(mktemp)
            ${lib.getExe pkgs.jq} '.extraKnownMarketplaces["context-mode"].source = {
              source: "github",
              repo: "mksglu/context-mode",
              ref: "v${ai.contextModeVersion}"
            }' ${settingsPath} > "$tmp"
            run install -m600 "$tmp" ${settingsPath}
            rm -f "$tmp"
          '';

          # Adopt pre-existing (unmanaged) ~/.claude state into the XDG location before
          # the links below would otherwise displace it to a backup.
          activation.claudeAdoptLegacyState = lib.hm.dag.entryBefore ["checkLinkTargets"] ''
            xdg_claude="${config.xdg.configHome}/claude"
            if [ -d "$HOME/.claude" ] && [ ! -L "$HOME/.claude" ] && [ ! -e "$xdg_claude" ]; then
              run mkdir -p "$(dirname "$xdg_claude")"
              run mv "$HOME/.claude" "$xdg_claude"
            fi
            if [ -f "$HOME/.claude.json" ] && [ ! -L "$HOME/.claude.json" ] && [ ! -e "$xdg_claude/.claude.json" ]; then
              run mkdir -p "$xdg_claude"
              run mv "$HOME/.claude.json" "$xdg_claude/.claude.json"
            fi
          '';

          # Point the legacy ~/.claude paths at the XDG location, which is the single
          # source of truth (configDir below).
          file = {
            ".claude".source = config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/claude";
            ".claude.json".source = config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/claude/.claude.json";
          };

          packages = with pkgs.llm-agents; [
            # Used by codecompanion
            claude-agent-acp
          ];
        };

        programs = {
          agent-skills.targets.claude.enable = true;

          claude-code = {
            package = lib.mkDefault pkgs.llm-agents.claude-code;
            mutableSettings = true;

            # enableMcpIntegration ships disabled servers in the hm plugin, where Claude ignores disabledMcpjsonServers and starts them.
            mcpServers = claudeMcpServers;

            inherit (ai) outputStyles;
            inherit settings;

            marketplaces = {
              inherit (inputs) ponytail;
            };

            configDir = "${config.xdg.configHome}/claude";

            context = ''
              ${builtins.readFile ./shared/AGENTS.md}
            '';

            # Language-specific rules loaded on-demand via `paths:` frontmatter.
            inherit (ai) rulesDir;

            lspServers = claudeCodeLsp;
          };
        };
      })
    ];
  }
