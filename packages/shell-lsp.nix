{
  lib,
  buildGo127Module,
  fetchFromGitHub,
}:
buildGo127Module rec {
  pname = "shell-lsp";
  version = "0.5.28";

  src = fetchFromGitHub {
    owner = "stubbedev";
    repo = "shell-lsp";
    rev = "8a2e5964eb6fbf7bc3adf5305272e5887eeea6b2";
    hash = "sha256-OWiavE4B4U4Ljm8RmgkI6v6660FqLpliJpYlf2eiqL0=";
  };

  vendorHash = "sha256-dEBxZtE1oDGY+sVSFo/B86pcfTZEgcSvb7EKKG7Zq6g=";
  doCheck = false;

  subPackages = ["."];

  env.CGO_ENABLED = 0;

  ldflags = ["-s" "-w" "-X main.version=${version}"];

  meta = {
    description = "Language server, linter and formatter for bash, zsh and POSIX sh";
    homepage = "https://github.com/stubbedev/shell-lsp";
    license = lib.licenses.mit;
    mainProgram = pname;
  };
}
