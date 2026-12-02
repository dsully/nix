{
  lib,
  buildGo127Module,
  fetchFromGitHub,
}:
buildGo127Module rec {
  pname = "shell-lsp";
  version = "0.5.27";

  src = fetchFromGitHub {
    owner = "stubbedev";
    repo = "shell-lsp";
    rev = "270459076c535199631f052d1c53e04625930654";
    hash = "sha256-EduePjhgCVC6q5hysKyspj3jD1LrC14nezX3/MqiacM=";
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
