{
  lib,
  my,
  pkgs,
  ...
}: let
  inherit (my.pkgs) magnitude;

  model = "hf:unsloth/Qwen3.5-4B-MTP-GGUF/Qwen3.5-4B-UD-Q4_K_XL.gguf";
  # model = "hf:AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF/Qwen4-35B-A3B-Uncensored-AD-IQ4_XS-00001-of-00002.gguf";
  modelsDirectory = "/ai/magnitude/models";
  magnitudeUrl = "http://127.0.0.1:10100";

  magnitudeKey = "/run/secrets/caddy/magnitude-api-key";
  renderMagnitudeConfig = (import ../../../lib/renderSecretJson.nix {inherit lib pkgs;}) {
    name = "magnitude-render-config";
    template = {
      autoDownloadUpdates = false;
      inherit modelsDirectory;
      onboarding = "Completed";
      network = {
        enabled = true;
        bind = "127.0.0.1";
        requireApiKey = true;
        allowedHosts = [];
      };
    };
    merge = ". * $managed[0] | .network.apiKey = $key";
  };

  provisionModel = pkgs.writeShellApplication {
    name = "magnitude-provision-keystone-model";
    runtimeInputs = [pkgs.curl pkgs.jq magnitude];

    text =
      # bash
      ''
        curl -fsS --max-time 5 --retry 60 --retry-all-errors --retry-delay 1 '${magnitudeUrl}/health' |
          jq -e '.state.hardware.backend == "cuda"' >/dev/null

        model_ready() {
          curl -fsS --max-time 5 '${magnitudeUrl}/inference/v1/models' |
            jq -e --arg id '${model}' 'any(.data[]; .id == $id and (.architecture.input_modalities | index("image") != null))' >/dev/null
        }

        if ! model_ready; then
          magnitude models pull '${model}' --context 32k
        fi
        magnitude models context '${model}' 32k
        magnitude models load '${model}'
        until model_ready; do sleep 2; done
      '';
  };
in {
  _module.args.magnitudeServer = {
    inherit model;
    url = magnitudeUrl;
  };

  modules.system.opnix.secrets = [
    {
      path = magnitudeKey;
      reference = "op://Services/Magnitude/credential";
      owner = "caddy";
      group = "caddy";
    }
  ];

  users = {
    groups.magnitude = {};
    users.magnitude = {
      group = "magnitude";
      isSystemUser = true;
    };
  };

  systemd.services.magnitude = {
    enable = true;
    description = "Magnitude CUDA inference server for Keystone";
    wantedBy = ["system-manager.target"];
    wants = ["network-online.target"];
    requires = ["opnix-secrets.service"];
    after = ["network-online.target" "opnix-secrets.service"];
    unitConfig.RequiresMountsFor = modelsDirectory;
    serviceConfig = {
      User = "magnitude";
      Group = "magnitude";
      StateDirectory = "magnitude";
      StateDirectoryMode = "0700";
      Environment = "HOME=/var/lib/magnitude";
      WorkingDirectory = "/var/lib/magnitude";
      LoadCredential = "api-key:${magnitudeKey}";
      ExecStartPre = "${lib.getExe renderMagnitudeConfig} /var/lib/magnitude/.magnitude/config.json %d/api-key";
      ExecStart = "${lib.getExe magnitude} serve";
      ExecStartPost = lib.getExe provisionModel;
      TimeoutStartSec = "20min";
      Restart = "on-failure";
      RestartSec = 10;
      NoNewPrivileges = true;
    };
  };
}
