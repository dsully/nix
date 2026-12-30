{
  lib,
  pkgs,
  stdenv,
  emptyFile,
}:
if stdenv.hostPlatform.isLinux
then
  pkgs.stdenv.mkDerivation rec {
    pname = "magnitude";
    version = "cli@0.3.58";

    src = pkgs.fetchurl {
      url = "https://github.com/magnitudedev/magnitude/releases/download/%40magnitudedev/${version}/magnitude-cli-only-linux-x64-gnu.tar.gz";
      hash = "sha256-ApufttKqStaGVc5RaEFrIjhLJWO3WePIQzG5I62NDfE=";
    };

    nativeBuildInputs = [pkgs.autoPatchelfHook];

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      # The CLI recognizes standalone bundles only under cli/<version>.
      resources="libexec/magnitude/cli/${lib.removePrefix "cli@" version}"
      install -Dm755 -t "$out/$resources" magnitude magnitude-command magnitude-service desktop-host.node
      install -Dm644 -t "$out/$resources" update-configuration.json update-trust.json
      install -Dm644 LICENSE "$out/share/licenses/magnitude/LICENSE"

      mkdir -p "$out/bin"

      ln -s "../$resources/magnitude" "$out/bin/magnitude"

      runHook postInstall
    '';

    meta = {
      description = "Open source inference engine";
      homepage = "https://github.com/magnitudedev/magnitude";
      license = lib.licenses.asl20;
      mainProgram = pname;
      platforms = lib.platforms.linux;
    };
  }
else emptyFile
