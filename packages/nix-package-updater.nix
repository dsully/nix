{
  lib,
  aws-lc,
  buildPackages,
  rustPlatform,
  fetchFromGitHub,
  installShellFiles,
  pkg-config,
  libgit2,
  openssl,
  sqlite,
  zlib,
  zstd,
  stdenv,
}:
rustPlatform.buildRustPackage rec {
  pname = "nix-package-updater";
  version = "0.8.3";

  src = fetchFromGitHub {
    owner = "dsully";
    repo = pname;
    rev = "438849d1434a2fc3a202f4a5eba15b9bdac427cc";
    hash = "sha256-ImcFWI8u1aIpzuq4mtSA+QxFt0yuRPi+/bDL1Dj6UWY=";
  };

  cargoHash = "sha256-pq2MMzACsSA1kQ9uS0FlsZK5rlwUnda32uYBT5KZh4s=";
  doCheck = false;

  nativeBuildInputs = [
    installShellFiles
    pkg-config
  ];

  buildInputs = [
    aws-lc
    libgit2
    openssl
    sqlite
    zlib
    zstd
  ];

  postInstall = lib.optionalString (stdenv.hostPlatform.emulatorAvailable buildPackages) (
    let
      emulator = stdenv.hostPlatform.emulator buildPackages;
    in ''
      installShellCompletion --cmd ${pname} \
        --bash <(${emulator} $out/bin/${pname} --completions bash) \
        --fish <(${emulator} $out/bin/${pname} --completions fish) \
        --zsh <(${emulator} $out/bin/${pname} --completions zsh)
    ''
  );

  meta = {
    description = "Update Nix Packages";
    homepage = "https://github.com/dsully/nix-package-updater";
    license = lib.licenses.mit;
    mainProgram = pname;
  };
}
