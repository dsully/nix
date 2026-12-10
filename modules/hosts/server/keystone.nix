{
  lib,
  magnitudeServer,
  my,
  pkgs,
  ...
}: let
  inherit (my.pkgs) keystone;

  address = "10.0.0.103";
  unifiAiportAddress = "10.0.0.104";
  unifiAiportName = "keystone-aiport-unifi";
  aiportPort = 8443;
  controller = "10.0.0.2";

  inherit (magnitudeServer) model;
  magnitudeUrl = magnitudeServer.url;

  acceleration = {
    provider = "openvino";
    openvino_device = "GPU";
    ffmpeg_hwaccel = "vaapi";
    ffmpeg_device = "/dev/dri/by-path/pci-0000:00:02.0-render";
  };

  keystoneService = name: configFile: {
    User = name;
    Group = name;
    SupplementaryGroups = ["media"];
    Environment = [
      "LIBVA_DRIVER_NAME=iHD"
      "LIBVA_DRIVERS_PATH=${pkgs.intel-media-driver}/lib/dri"
      "OCL_ICD_VENDORS=${pkgs.intel-compute-runtime}/etc/OpenCL/vendors"
    ];
    StateDirectory = name;
    StateDirectoryMode = "0700";
    WorkingDirectory = "/var/lib/${name}";
    ExecStart = "${lib.getExe keystone} run -c ${configFile}";
    Restart = "on-failure";
    RestartSec = 5;
    NoNewPrivileges = true;
  };

  keystoneConfig = (pkgs.formats.yaml {}).generate "keystone.yaml" {
    state_dir = "/var/lib/keystone";
    controller.host = controller;

    device = {
      bind_host = address;
      advertise_ip = address;
      sync_postgres_password = true;
      postgres_admin_url = "postgresql:///postgres?host=/run/keystone-db&user=keystone";
    };

    aiport = {
      enabled = true;
      mgmt_port = aiportPort;
    };

    acceleration =
      acceleration
      // {
        cpu_models = ["stt:whisper-base:encoder"];
      };

    enhance.enabled = true;
    faces.enabled = true;
    lpr.enabled = true;
    stt.enabled = true;

    embeddings = {
      enabled = true;
      backend = "clip";
    };

    vision = {
      provider = "openai-compatible";
      base_url = "${magnitudeUrl}/inference/v1";
      inherit model;
      timeout_seconds = 180;
      max_concurrency = 1;
      max_tokens = 384;
      extra_body.reasoning_effort = "none";
    };

    web = {
      enabled = true;
      bind_host = "127.0.0.1";
      port = 8088;
    };
  };

  unifiAiportConfig = (pkgs.formats.yaml {}).generate "${unifiAiportName}.yaml" {
    state_dir = "/var/lib/${unifiAiportName}";
    controller.host = controller;

    device = {
      enabled = false;
      discovery_enabled = false;
    };

    aiport = {
      enabled = true;
      hostname = unifiAiportName;
      bind_host = unifiAiportAddress;
      advertise_ip = unifiAiportAddress;
      mgmt_port = aiportPort;
    };

    web.enabled = false;

    inherit acceleration;
  };

  # Protect hardcodes :443 for AI Port adoption; Caddy keeps its wildcard listener.
  rules = pkgs.writeText "keystone.nft" ''
    destroy table ip keystone
    table ip keystone {
      chain aiport {
        type nat hook prerouting priority dstnat; policy accept;
        ip saddr ${controller} ip daddr ${address} tcp dport 443 dnat to ${address}:${toString aiportPort}
        ip saddr ${controller} ip daddr ${unifiAiportAddress} tcp dport 443 dnat to ${unifiAiportAddress}:${toString aiportPort}
      }
      chain protect {
        type filter hook input priority filter; policy accept;
        ip daddr ${address} tcp dport { 5432, 8080 } ip saddr != ${controller} drop
        ip daddr { ${address}, ${unifiAiportAddress} } tcp dport { 443, ${toString aiportPort} } ip saddr != ${controller} drop
        ip daddr { ${address}, ${unifiAiportAddress} } tcp dport ${toString aiportPort} ct status & dnat != dnat drop
      }
    }
  '';
in {
  users = {
    groups = lib.genAttrs ["keystone" "keystone-db" unifiAiportName] (_: {});
    users = lib.genAttrs ["keystone" "keystone-db" unifiAiportName] (name: {
      group = name;
      isSystemUser = true;
    });
  };

  systemd.services = {
    keystone-network = {
      enable = true;
      description = "Restrict Keystone adoption and search to UniFi Protect";
      wants = ["network-online.target"];
      after = ["network-online.target"];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        # System Manager installs the Netplan file without reconfiguring the live interface.
        ExecStart =
          ["${pkgs.nftables}/bin/nft -f ${rules}"]
          ++ map (ip: "${pkgs.iproute2}/bin/ip -4 address replace ${ip}/24 broadcast + dev eth0 noprefixroute") [address unifiAiportAddress];
        ExecReload = "${pkgs.nftables}/bin/nft -f ${rules}";
        ExecStop = "${pkgs.nftables}/bin/nft delete table ip keystone";
      };
    };

    keystone-db = import ./keystone-db.nix {inherit lib pkgs keystone address controller;};

    keystone = {
      enable = true;
      description = "Keystone AI Key and AI Port for UniFi Protect";
      wantedBy = ["system-manager.target"];
      requires = ["keystone-db.service" "keystone-network.service"];
      wants = ["magnitude.service"];
      after = ["keystone-db.service" "keystone-network.service" "magnitude.service"];
      serviceConfig = keystoneService "keystone" keystoneConfig;
    };

    ${unifiAiportName} = {
      enable = true;
      description = "Keystone AI Port for UniFi cameras";
      wantedBy = ["system-manager.target"];
      requires = ["keystone-network.service"];
      after = ["keystone-network.service"];
      serviceConfig = keystoneService unifiAiportName unifiAiportConfig;
    };
  };
}
