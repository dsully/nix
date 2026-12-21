{
  config,
  lib,
  mkUserModule,
  my,
  pkgs,
  ...
}:
mkUserModule {
  name = "spmx";

  home = let
    cacheDir = "${config.xdg.cacheHome}/spmx";
    shimsDir = "${cacheDir}/shims";
  in
    lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
      home = {
        packages = [my.pkgs.spmx];

        sessionVariables = {
          SPMX_SHIMS_DIR = shimsDir;
          SPMX_STORE_DIR = "${cacheDir}/store";
          SPMX_COMPILATION_CACHE_DIR = "${cacheDir}/compilation-cache";
        };

        # The shims drop their own dir from PATH to find the real tools, so it must precede /usr/bin.
        sessionPath = lib.mkBefore [shimsDir];
      };

      # Mirrors `spmx setup`, which would copy the binary to ~/.spmx/bin and go stale on upgrade.
      xdg.cacheFile =
        lib.genAttrs (map (n: "spmx/shims/${n}") ["flutter" "swift" "xcodebuild"]) (_: {
          source = lib.getExe my.pkgs.spmx;
        })
        // {
          "spmx/shims/xcrun" = {
            executable = true;
            text = ''
              #!/bin/sh
              # spmx-managed xcrun wrapper
              if [ "''${SPMX_DISABLE:-}" = "1" ] || [ "''${SPMX_DISABLE:-}" = "true" ]; then
                exec /usr/bin/xcrun "$@"
              fi
              case "''${1:-}" in
                xcodebuild|swift)
                  SHIMS_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
                  TOOL="$1"
                  shift
                  exec "''${SHIMS_DIR}/''${TOOL}" "$@"
                  ;;
                *)
                  exec /usr/bin/xcrun "$@"
                  ;;
              esac
            '';
          };
        };
    };
}
