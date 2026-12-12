{
  lib,
  pkgs,
  stdenv,
}: let
  packages = {
    aarch64-darwin = {
      asset = "magnitude-acn-darwin-arm64";
      executable = "magnitude";
      hash = "sha256-q1Nohdpy0M43tn3fHRiSac6M3so0+ee2Uxw8P0Qq+X4=";
    };
    x86_64-linux = {
      asset = "magnitude-cli-only-linux-x64-gnu";
      hash = "sha256-xtCzfT5TVoxfrkczAgfkpjRDT4OiEgeyWax8ok0/pmU=";
    };
  };
  source =
    packages.${stdenv.hostPlatform.system}
      or (throw "Unsupported system: ${stdenv.hostPlatform.system}");
in
  pkgs.stdenv.mkDerivation rec {
    pname = "magnitude";
    version = "cli@0.3.28";

    src = pkgs.fetchurl {
      url = "https://github.com/magnitudedev/magnitude/releases/download/%40magnitudedev/${version}/${source.asset}.tar.gz";
      inherit (source) hash;
    };

    nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [pkgs.autoPatchelfHook];

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      ${
        if stdenv.hostPlatform.isLinux
        then
          # bash
          ''
            # The CLI recognizes standalone bundles only under cli/<version>.
            resources="libexec/magnitude/cli/${lib.removePrefix "cli@" version}"
            install -Dm755 -t "$out/$resources" magnitude magnitude-command magnitude-service desktop-host.node
            install -Dm644 -t "$out/$resources" update-configuration.json update-trust.json
            install -Dm644 LICENSE "$out/share/licenses/magnitude/LICENSE"

            mkdir -p "$out/bin"

            ln -s "../$resources/magnitude" "$out/bin/magnitude"
          ''
        else ''
          install -Dm755 ${source.executable} "$out/bin/magnitude"
        ''
      }

      runHook postInstall
    '';

    meta = {
      description = "Open source inference engine";
      homepage = "https://github.com/magnitudedev/magnitude";
      license = lib.licenses.asl20;
      mainProgram = pname;
      platforms = builtins.attrNames packages;
    };
  }
