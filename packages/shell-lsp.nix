{
  lib,
  buildGo127Module,
  fetchFromGitHub,
}:
buildGo127Module rec {
  pname = "shell-lsp";
  version = "0.5.29";

  src = fetchFromGitHub {
    owner = "stubbedev";
    repo = "shell-lsp";
    rev = "05c7f2b897cb167ca52105ec352bb6ab7c380cfa";
    hash = "sha256-Ct727qmSvHS/Rr/QYVO/xNWqpvx2i5hPtW1UHPCG/tk=";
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
