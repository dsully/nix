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
  version = "0.8.4";

  src = fetchFromGitHub {
    owner = "dsully";
    repo = pname;
    rev = "b60fa4497ac42baf467212cf08603f9336450552";
    hash = "sha256-NA2mlTdHjJ4jF9D743p/JtvP1Yq5qfMkg4oPXF1YXRA=";
  };

  cargoHash = "sha256-YSaAOjz9lsIgDi4+NCAB4VZcj1rqF1NAuRBe5FvJEpg=";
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
