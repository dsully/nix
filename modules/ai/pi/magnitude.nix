{
  config,
  lib,
  pkgs,
  piPath,
}: let
  keyPath = ".config/pi/agent/magnitude-api-key";
  renderPiModels = (import ../../../lib/renderSecretJson.nix {inherit lib pkgs;}) {
    name = "magnitude-render-pi-models";
    template = {
      baseUrl = "https://magnitude.sully.org/inference/v1";
      api = "openai-completions";
    };
    merge = ''
      if .providers != null and (.providers | type) != "object" then error("Expected a Pi providers object")
      else .providers.magnitude = ($managed[0] + {apiKey: $key}) end
    '';
  };
in {
  home.activation.magnitudePiModels = lib.hm.dag.entryAfter ["writeBoundary" "retrieveOpnixSecrets"] ''
    models=${lib.escapeShellArg "${piPath}/models.json"}
    if [[ -L "$models" ]]; then
      echo "Refusing to overwrite symlink: $models" >&2
      exit 1
    fi
    run ${lib.getExe renderPiModels} "$models" ${lib.escapeShellArg "${config.home.homeDirectory}/${keyPath}"}
  '';

  programs.onepassword-secrets.secrets.magnitudeApiKey = {
    reference = "op://Services/Magnitude/credential";
    path = keyPath;
  };
}
