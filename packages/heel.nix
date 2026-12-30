{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "heel";
  version = "0.0.3";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/heel";
    rev = "353c4adcd39960483ecee6fff0bd1a78ceddef7d";
  };

  cargoHash = "sha256-xk/eVc3t1TOIX9BBsbLERQkU/dHFeqrm2IKhfV/0nTA=";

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
