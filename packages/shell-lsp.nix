{
  lib,
  buildGo127Module,
  fetchFromGitHub,
}:
buildGo127Module rec {
  pname = "shell-lsp";
  version = "0.5.38";

  src = fetchFromGitHub {
    owner = "stubbedev";
    repo = "shell-lsp";
    rev = "5757556740e5882415a9872852ba401ea4d0853b";
    hash = "sha256-XOmvAJyEI8MS5FXNaygq59jhVkDMqSyjjmTYocFr3bc=";
  };

  vendorHash = "sha256-PkILE63+GugL/GFu7NPMUPHH2hOAwdHwrFqdLojWWow=";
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
