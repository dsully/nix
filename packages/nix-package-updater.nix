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
  version = "0.8.2";

  src = fetchFromGitHub {
    owner = "dsully";
    repo = pname;
    rev = "f07077b27a27d7217c275f10b591b820f89fb117";
    hash = "sha256-hMhkk1E05mQvEdBMrCsTDz8gilyXNB292kw0XwRyulY=";
  };

  cargoHash = "sha256-xLkRCIANpjpmRCKr7CT2dHRN/lFSeplNHt31LXFFtjY=";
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
