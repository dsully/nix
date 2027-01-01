{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "syncinator";
  version = "0.0.12";

  src = fetchGit {
    url = "ssh://git@github.com/dsully/syncinator";
    rev = "71641d86e83a4c2b6c91679ac83303047ce253f3";
  };

  cargoHash = "sha256-6vqoQt/cqJJlte/qLEl9xyBy8wNQe9wjtYqwl+KeAXI=";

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
