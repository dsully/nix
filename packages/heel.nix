{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "heel";
  version = "0.0.7";

  src = fetchGit {
    url = "ssh://git@github.com/dsully/heel";
    rev = "f34ab6d2c5a28b8ff33e00ee689cc5f7e2cf2e3e";
  };

  cargoHash = "sha256-NQC98W939J0obMkTwGVTTB4CAUiugMlvr2IC//drO1k=";

  nativeBuildInputs = [installShellFiles];

  doCheck = false;

  postInstall = ''
    installShellCompletion --cmd heel \
      --bash <($out/bin/heel completions bash) \
      --fish <($out/bin/heel completions fish) \
      --zsh <($out/bin/heel completions zsh)
  '';

  meta = {
    description = "Git Repository Updater";
    homepage = "https://github.com/dsully/heel";
    mainProgram = pname;
  };
}
