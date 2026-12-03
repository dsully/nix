{
  config,
  mkUserModule,
  pkgs,
  lib,
  my,
  ...
}: let
  signedLolcate = "${config.home.homeDirectory}/.local/libexec/lolcate";
in
  mkUserModule {
    name = "lolcate";

    home = lib.mkMerge [
      {
        home.packages = [
          my.pkgs.lolcate-rs
        ];
      }

      (lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        systemd.user.services.lolcate = {
          Unit.Description = "Update lolcate database";

          Service = {
            Type = "oneshot";
            ExecStart = "${lib.getExe my.pkgs.lolcate-rs} --all --update";
            Nice = 19;
            IOSchedulingClass = "idle";
            IOSchedulingPriority = 7;
          };
        };

        systemd.user.timers.lolcate = {
          Unit.Description = "Update lolcate database every 6 hours";

          Timer = {
            OnCalendar = "0/6:00:00"; # Every 6 hours starting at midnight
            Persistent = true;
          };

          Install.WantedBy = ["timers.target"];
        };
      })

      (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        home.activation.lolcateSign = lib.hm.dag.entryAfter ["writeBoundary"] (import ../../lib/signedCopy.nix {
          inherit lib;
          src = lib.getExe my.pkgs.lolcate-rs;
          dst = signedLolcate;
          identifier = "org.sully.lolcate";
        });

        launchd.agents.lolcate = {
          enable = true;
          waitForNixStore = false;
          config = {
            Label = "localhost.lolcate";

            ProgramArguments = [
              signedLolcate
              "--all"
              "--update"
            ];

            RunAtLoad = true;

            StartCalendarInterval = [
              {Hour = 0;}
              {Hour = 6;}
              {Hour = 12;}
              {Hour = 18;}
            ];

            ProcessType = "Background";
            LowPriorityIO = true;
          };
          domain = lib.mkDefault "gui";
        };
      })
    ];
  }
