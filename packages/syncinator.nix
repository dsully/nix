{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "syncinator";
  version = "0.0.7";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/syncinator";
    rev = "3798a0ea9cd9fbcc73801c6cbb3efc168a8058a9";
  };

  cargoHash = "sha256-Sdrq5hNn0M4Nz9xyuRncFOIJcRldjRMsFB8g8oH3IyE=";

  env.SYNCINATOR_VERSION = "${version}+${src.shortRev}";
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
