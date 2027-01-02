{
  config,
  lib,
  mkUserModule,
  my,
  pkgs,
  ...
}: let
  port = 7337;

  # Tailscale addresses, because Tailscale names don't resolve on the server.
  # Print a host's `id` there with `syncinator id`. A host without one is left out.
  hosts = lib.filterAttrs (_: host: host.id != "") {
    jarvis = {
      address = "100.89.240.74";
      id = "948138473c5ea3c6192954f7aa2a33193d2e687b928a01e54ad973b8a6a9e0c7";
    };
    server = {
      address = "100.64.249.64";
      id = "2e6f1eafa7aecb04fcd77136c53b07d3b32022bf4c75e3c103f638cf05786f68";
    };
    zap = {
      address = "100.127.204.51";
      id = "edac4f6b1de385c7ff8f9797ee85799a0e7cf6078dc964ddf2c4d36ed56cc0cc";
    };
  };

  ignore = [
    "decompiled/"
    ".worktree/"
    ".worktrees/"
    ".DS_Store"
    "*.sync-conflict-*"
    ".stfolder/"
    ".stversions/"
    ".stignore"
    ".stglobalignore"
  ];

  everywhere = lib.genAttrs (lib.attrNames hosts) (_: "both");

  paths = {
    archive = {
      path = "~/dev/archive";
      modes = {
        jarvis = "both";
        server = "both";
      };
    };

    forked = {
      path = "~/dev/forked";
      modes = {
        jarvis = "send";
        server = "receive";
      };
    };

    home = {
      path = "~/dev/home";
      modes = everywhere;
      ignore = ["/fullframe/data/server"];
    };

    src = {
      path = "~/dev/src";
      modes = {
        jarvis = "both";
        server = "both";
      };
    };

    userscripts = {
      path = "~/dev/userscripts";
      modes = {
        jarvis = "both";
        server = "both";
        zap = "receive";
      };
    };
  };

  name = config.system.hostName;
  ownPaths = lib.filterAttrs (_: path: path.modes ? ${name}) paths;

  # A receive-only host may have one peer, so it syncs with jarvis only.
  peersOf = path: let
    linked = host: name == "jarvis" || host == "jarvis" || (path.modes.${name} != "receive" && path.modes.${host} != "receive");
  in
    lib.filter linked (lib.remove name (lib.attrNames path.modes));

  configFile = (pkgs.formats.toml {}).generate "syncinator-config" {
    inherit name ignore;

    peers = lib.mapAttrs (_: host: {
      inherit (host) id;
      address = "${host.address}:${toString port}";
    }) (lib.getAttrs (lib.unique (lib.concatMap peersOf (lib.attrValues ownPaths))) hosts);

    paths =
      lib.mapAttrs (_: path: {
        inherit (path) path;
        mode = path.modes.${name};
        peers = peersOf path;
        ignore = path.ignore or [];
      })
      ownPaths;
  };

  exe = lib.getExe my.pkgs.syncinator;
in
  mkUserModule {
    name = "syncinator";
    default = false;

    home = lib.mkMerge [
      {home.packages = [my.pkgs.syncinator];}

      (lib.mkIf (hosts ? ${name}) (lib.mkMerge [
        {xdg.configFile."syncinator/config.toml".source = configFile;}

        (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
          launchd.agents.syncinator = {
            enable = true;
            config = {
              Label = "localhost.syncinator";
              ProgramArguments = [exe "run"];

              EnvironmentVariables = {
                PATH = "${lib.makeBinPath [pkgs.git]}:/usr/bin:/bin";
                # Restarts the daemon when only the config changes.
                CONFIG = "${configFile}";
              };

              KeepAlive = true;
              RunAtLoad = true;
              StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/syncinator.log";
            };
            domain = lib.mkDefault "gui";
          };
        })

        (lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
          systemd.user.services.syncinator = {
            Unit = {
              Description = "Keep folders the same on several hosts";
              StartLimitIntervalSec = 0;
              X-Restart-Triggers = ["${configFile}"];
            };

            Service = {
              ExecStart = "${exe} run";
              Environment = ["PATH=${lib.makeBinPath [pkgs.git]}"];
              Restart = "always";
              RestartSec = 5;
              Nice = 10;
            };

            Install.WantedBy = ["default.target"];
          };
        })
      ]))
    ];
  }
