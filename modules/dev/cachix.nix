{
  config,
  lib,
  mkUserModule,
  my,
  pkgs,
  ...
}: let
  cacheName = "dsully";
  tokenPath = ".config/cachix/auth-token";

  systemHomeDir =
    if pkgs.stdenv.hostPlatform.isDarwin
    then "/Users/${config.system.userName}"
    else "/home/${config.system.userName}";

  # Private builds; outputs whose closure contains one of these are never pushed.
  excludeNames = ["fullframe" "qbit-port-update" "qbit-tools" "rex"];
  excludeRegex = "^/nix/store/[a-z0-9]{32}-(${lib.concatStringsSep "|" excludeNames})(-|$)";

  # Nix stops building when the hook exits non-zero, so a failed push only logs.
  postBuildHook = pkgs.writeShellScript "cachix-post-build-hook" ''
    token=${systemHomeDir}/${tokenPath}
    [ -r "$token" ] || exit 0
    export PATH=${config.nix.package}/bin:$PATH

    push=()

    for path in $OUT_PATHS; do
      if ! closure=$(nix path-info --recursive "$path"); then
        echo "cachix-post-build-hook: skipping $path, closure lookup failed" >&2
      elif ${pkgs.gnugrep}/bin/grep -qE '${excludeRegex}' <<<"$closure"; then
        echo "cachix-post-build-hook: skipping private $path" >&2
      else
        push+=("$path")
      fi

    done
    [ ''${#push[@]} -gt 0 ] || exit 0

    CACHIX_AUTH_TOKEN=$(<"$token") ${my.pkgs.nix-package-updater}/bin/nix-cache-push ${cacheName} "''${push[@]}" \
      || echo "cachix-post-build-hook: push failed for ''${push[*]}" >&2
  '';
in
  mkUserModule {
    name = "cachix";

    parts.postBuildHook.system = {system.nixSettings.post-build-hook = "${postBuildHook}";};
    default = false;

    home.programs.onepassword-secrets = {
      enable = true;
      secrets.cachixAuthToken = {
        reference = "op://Services/Cachix/token";
        path = tokenPath;
      };
    };

    parts.watchStore = {
      default = false;
      home = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        launchd.agents.cachix-watch-store = {
          enable = true;
          waitForNixStore = false;
          config = {
            ProgramArguments = [
              "${pkgs.writeShellScript "cachix-watch" ''
                export CACHIX_AUTH_TOKEN=$(cat ${config.home.homeDirectory}/${tokenPath})
                exec ${pkgs.cachix}/bin/cachix watch-store ${cacheName}
              ''}"
            ];
            KeepAlive = true;
            RunAtLoad = true;
            ProcessType = "Background";
            StandardOutPath = "${config.xdg.cacheHome}/cachix-watch-store.log";
            StandardErrorPath = "${config.xdg.cacheHome}/cachix-watch-store.log";
          };
          domain = lib.mkDefault "gui";
        };
      };
    };
  }
