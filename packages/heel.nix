{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "heel";
  version = "0.0.4";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/heel";
    rev = "7ae9107021c97ec67cdcf87f5a5d1bd61c001cb1";
  };

  cargoHash = "sha256-mb4yxGBaxm6ZWy+LduuNHq34ojOwCTtec62miPKbHGM=";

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
