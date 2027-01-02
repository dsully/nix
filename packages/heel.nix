{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "heel";
  version = "0.0.5";

  src = fetchGit {
    url = "ssh://git@github.com/dsully/heel";
    rev = "561991b9215138a32d878b7c614a4ecdfe3ec241";
  };

  cargoHash = "sha256-Ek/vQDGQhBFrwXKv63gLDL7CYppka8LTnDIBR+etlCE=";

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
