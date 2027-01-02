{
  installShellFiles,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "heel";
  version = "0.0.8";

  src = fetchGit {
    url = "ssh://git@github.com/dsully/heel";
    rev = "98abacb1d00668401e2fbb8574fd9b2a718813cf";
  };

  cargoHash = "sha256-yD3AcGCu1FVg01vtgt8gfuCEY3aYPCNF91/rJOvEifQ=";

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
