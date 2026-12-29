{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "heel";
  version = "0.0.2";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/heel";
    rev = "20be7327936854e46d9e8d41d5f40b4137976c2e";
  };

  cargoHash = "sha256-CLc7FOnXhjZmunZBfDeNUZ/184uKm7NIjZLI3X2ht4M=";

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
