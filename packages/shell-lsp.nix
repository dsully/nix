{
  lib,
  buildGo127Module,
  fetchFromGitHub,
}:
buildGo127Module rec {
  pname = "shell-lsp";
  version = "0.5.31";

  src = fetchFromGitHub {
    owner = "stubbedev";
    repo = "shell-lsp";
    rev = "402f8c100688465496c9651837ffeac30159da3f";
    hash = "sha256-5QN9gZ55aporWJ7/a92O6hpUQmjJ4XuuzjcCJEE6i3Q=";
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
