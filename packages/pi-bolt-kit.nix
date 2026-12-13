{
  lib,
  pkgs,
  stdenv,
}: let
  packages = {
    aarch64-darwin = {
      suffix = "darwin-arm64";
      hash = "sha256-GJ8c33EHa0l09MYHIAtcOqEM4DDBWMujiL7s4duMD4E=";
    };
    x86_64-linux = {
      suffix = "linux-x64";
      hash = "sha256-A9IRKso3x4fYHDPRPEnw4teEV79py7JvgzH2c1Knpqs=";
    };
  };
  source =
    packages.${stdenv.hostPlatform.system}
      or (throw "Unsupported system: ${stdenv.hostPlatform.system}");
in
  # Keep version in step with pi-bolt.nix: `pi compile --kit` takes only the matching release's archive.
  pkgs.stdenv.mkDerivation rec {
    pname = "pi-bolt-kit";
    version = "1.4.9";

    src = pkgs.fetchurl {
      url = "https://github.com/opensec-git/Pi-Bolt/releases/download/bolt-v${version}/${pname}-${source.suffix}.tar.gz";
      inherit (source) hash;
    };

    nativeBuildInputs = [pkgs.gnutar pkgs.gzip];
    patches = [
      ../overlays/patches/pi-bolt-kit/add-gpt-6.3-astra.patch
      ../overlays/patches/pi-bolt-kit/shorten-magnitude-model-labels.patch
    ];

    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      tar --sort=name --mtime=@1 --owner=0 --group=0 --numeric-owner \
        -czf "$out/archive.tar.gz" -C .. "pi-bolt-kit-${source.suffix}"
      runHook postInstall
    '';

    meta = {
      description = "Pi-Bolt compile kit for `pi compile --kit`";
      homepage = "https://github.com/opensec-git/Pi-Bolt";
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      platforms = builtins.attrNames packages;
    };
  }
