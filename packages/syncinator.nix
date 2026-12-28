{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage {
  pname = "syncinator";
  version = "0.0.4";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/syncinator";
    rev = "a8550f76610078e8e9bbe4c0e683d4c05694c95f";
  };

  cargoHash = "sha256-0EAgAR+O9ewm7x43MMA0iJgq5RijRbzf60P1nq0W+P4=";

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
