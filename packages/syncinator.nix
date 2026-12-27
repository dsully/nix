{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage {
  pname = "syncinator";
  version = "0.0.3";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/syncinator";
    rev = "e2ddf726ec3643e813a44de445939b0cf460730c";
  };

  cargoHash = "sha256-KxWUjEVW6Ep/eQYqK9mrwmSaNBup23Ud6GNCLCDxVYw=";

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
