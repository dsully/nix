{
  config,
  lib,
  my,
  ...
}: let
  inherit (my.pkgs) fullframe;

  # Must match the Caddyfile's /media root.
  dataDir = "/bits/photos/fullframe";
in {
  users = {
    users.fullframe = {
      isSystemUser = true;
      group = "fullframe";
      description = "fullframe photo site";
      home = dataDir;
    };

    # Caddy reads derivatives/ through this group.
    groups.fullframe.members = ["caddy" config.system.userName];
  };

  environment.systemPackages = [fullframe];

  systemd.tmpfiles.rules = ["d ${dataDir} 0750 fullframe fullframe -"];

  # Stop this before `fullframe import` or `rotate`: each starts its own job worker.
  systemd.services.fullframe = {
    enable = true;
    description = "fullframe photo site";
    wantedBy = ["system-manager.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];
    unitConfig.RequiresMountsFor = dataDir;
    serviceConfig = {
      Type = "simple";
      User = "fullframe";
      Group = "fullframe";

      # Loopback only: the app trusts X-Forwarded-Proto/-Host from Caddy.
      ExecStart = "${lib.getExe fullframe} --data-dir ${dataDir} serve --listen 127.0.0.1:8080";
      Environment = "RUST_LOG=info";

      # Group-readable so Caddy (in the fullframe group) can serve derivatives/.
      UMask = "0027";
      Restart = "on-failure";
      RestartSec = 5;
      TimeoutStopSec = 45;

      NoNewPrivileges = true;
      CapabilityBoundingSet = "";
      ProtectSystem = "strict";
      ReadWritePaths = dataDir;
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectClock = true;
      ProtectHostname = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectKernelLogs = true;
      ProtectControlGroups = true;
      ProtectProc = "invisible";
      RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
      SystemCallFilter = "@system-service";
      SystemCallErrorNumber = "EPERM";
    };
  };
}
