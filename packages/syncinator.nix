{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "syncinator";
  version = "0.0.5";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/syncinator";
    rev = "11a0960db88c8977e7e76bc4ebb565eb5dafa479";
  };

  cargoHash = "sha256-LdGz6Yoj8Kn0vxJj/gmishs5pU74Sigcbl36WUdGWfg=";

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
