{
  lib,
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
  version = "0.8.0";

  src = fetchFromGitHub {
    owner = "dsully";
    repo = pname;
    rev = "1c2c4f8021bb9e9ba301990ae5d8694ede76f932";
    hash = "sha256-zHe199wmZdSADtp72ILv7CGMhFEWaDYh9TMXR77CZDw=";
  };

  cargoHash = "sha256-4UER3zTWbYFbPZwg9UwSvJW3T893L1vEbJrI7E3hvJk=";
  doCheck = false;

  nativeBuildInputs = [
    installShellFiles
    pkg-config
  ];

  buildInputs = [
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
