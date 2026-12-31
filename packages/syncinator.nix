{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "syncinator";
  version = "0.0.11";

  src = fetchGit {
    url = "ssh://git@github.com/dsully/syncinator";
    rev = "105db9d0d9aeacb1b96d191300987c726b0d75ad";
  };

  cargoHash = "sha256-TdYeNtPtihBYo3Zy5QXma61NU2r6vg902vjh/EOpkck=";

  env = {
    SYNCINATOR_VERSION = "${version}+${src.shortRev}";
    CARGO_PROFILE_RELEASE_LTO = "thin";
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
  };

  nativeBuildInputs = [installShellFiles];

  # nixpkgs' cargo-setup-hook sets this, which overrides rusqlite's `bundled` feature.
  preBuild = "unset LIBSQLITE3_SYS_USE_PKG_CONFIG";
  doCheck = false;

  postInstall = ''
    installShellCompletion --cmd syncinator \
      --bash <($out/bin/syncinator completions bash) \
      --fish <($out/bin/syncinator completions fish) \
      --zsh <($out/bin/syncinator completions zsh)
  '';

  meta = {
    description = "Keeps folders the same on several hosts";
    homepage = "https://github.com/dsully/syncinator";
    mainProgram = "syncinator";
  };
}
