{
  config,
  lib,
  mkUserModule,
  pkgs,
  ...
}: let
  # Default is 15 months; tombstones from churned trees bloat the DB and slow need/completion queries.
  deleteRetention = "--db-delete-retention-interval=24h";
in
  mkUserModule {
    name = "syncthing";
    default = false;

    home = lib.mkMerge [
      {
        # Copied, not linked: these folders sync, and a /nix/store symlink would sync as a dangling link.
        home.activation.syncthingIgnores = lib.hm.dag.entryAfter ["writeBoundary"] ''
          for dir in "$HOME/dev/home" "$HOME/dev/src"; do
            if [ -d "$dir" ]; then
              run install -m 0644 ${./stglobalignore} "$dir/.stglobalignore"
            fi
          done
        '';
      }

      (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        targets.darwin.defaults."com.github.xor-gate.syncthing-macosx".Arguments = deleteRetention;
      })

      (lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        home.packages = [pkgs.syncthing];

        services.syncthing = {
          enable = true;
          extraOptions = ["--log-level=WARN" deleteRetention];
          overrideDevices = false;
          overrideFolders = false;

          settings = {
            devices = {
              jarvis.id = "CJJNY5K-SNQH3XE-ECXUC6U-KI23MC7-GV5SPSZ-5AYUOCC-7YCUBLD-T2TU5AU";
              server.id = "XJ2IXBX-2MECPAU-VNQW4KW-XDHL7VP-HJ6WWHQ-IVUH6JN-L2DJYXC-KU2XAAO";
              zap.id = "YM2JONQ-CEWHM7Z-3DXAB4E-SZ4KCOX-QC6HAQI-3XCHVPE-PR5IWJA-SXXCNQC";
            };

            folders.dev-home = {
              label = "dev personal";
              path = "${config.home.homeDirectory}/dev/home";
              devices = ["jarvis" "server" "zap"];
              rescanIntervalS = 86400;
              ignorePatterns = ["#include .stglobalignore" "/fullframe/data/server"];
            };
          };
        };
      })
    ];
  }
