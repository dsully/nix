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
    rev = "b206d36fc08c8a283c2c5e4a75f440b93d8885f9";
    hash = "sha256-4Cp61kHWA6dhmR4xgsqxD/MTA0FFF9HSQA394l/bfXQ=";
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
