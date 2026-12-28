{
  lib,
  pkgs,
  stdenv,
}: let
  packages = {
    aarch64-darwin = {
      suffix = "darwin-arm64";
      hash = "sha256-LgPeaAVDajh8U2GQevWHCBfjh3sBiCjdXOn0Q7eNpa0=";
    };
    x86_64-linux = {
      suffix = "linux-x64";
      hash = "sha256-3sQPvykI91n3uHO6vuRB3gmwmuYq4l8jsCCT/xz7O6I=";
    };
  };
  source =
    packages.${stdenv.hostPlatform.system}
      or (throw "Unsupported system: ${stdenv.hostPlatform.system}");
in
  pkgs.stdenv.mkDerivation rec {
    pname = "csskit";
    version = "0.0.44";

    src = pkgs.fetchurl {
      url = "https://github.com/csskit/csskit/releases/download/v${version}/csskit-${source.suffix}";
      inherit (source) hash;
    };

    nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [pkgs.autoPatchelfHook];
    buildInputs = lib.optionals stdenv.hostPlatform.isLinux [stdenv.cc.cc.lib];

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall

      install -m755 -D $src $out/bin/csskit

      runHook postInstall
    '';

    meta = {
      description = "Refreshing CSS";
      homepage = "https://github.com/csskit/csskit";
      changelog = "https://github.com/csskit/csskit/blob/v${version}/CHANGELOG.md";
      license = lib.licenses.mit;
      mainProgram = pname;
    };
  }
