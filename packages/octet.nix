{
  lib,
  pkgs,
  stdenv,
}: let
  packages = {
    aarch64-darwin = {
      suffix = "aarch64-apple-darwin";
      hash = "sha256-B4c9ix3hEK3d3k5oVAeIMR9mwzc54ZS3q8g05a4MQw4=";
    };
    x86_64-linux = {
      suffix = "x86_64-unknown-linux-gnu";
      hash = "sha256-L6W7qr7KWdtU5ic9isgPgd4eCPUveSum698HBjzwA2M=";
    };
  };
  source =
    packages.${stdenv.hostPlatform.system}
      or (throw "Unsupported system: ${stdenv.hostPlatform.system}");
in
  pkgs.stdenv.mkDerivation rec {
    pname = "octet";
    version = "0.10.10";

    src = pkgs.fetchurl {
      url = "https://github.com/skaft-software/octet/releases/download/v${version}/octet-${version}-${source.suffix}.tar.gz";
      inherit (source) hash;
    };

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall

      install -m755 -Dt $out/bin octet octet-host

      runHook postInstall
    '';

    meta = {
      description = "Pi-compatible coding agent in Rust";
      homepage = "https://github.com/skaft-software/octet";
      license = lib.licenses.mit;
      mainProgram = pname;
    };
  }
