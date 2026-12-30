{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "syncinator";
  version = "0.0.8";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/syncinator";
    rev = "0cdaa7f529d47b6d02c5eb717b6fc71ffc9eaa5b";
  };

  cargoHash = "sha256-3mhmBIQMxDyNjuU9zhM/Yaqxq7F8RN9limj6hBmyFBY=";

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
