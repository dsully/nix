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
    rev = "4c9e74c25a5553af7c26c666764e54e14d7c77e0";
    hash = "sha256-9WIgLga/DSQwrXgX1bTgqiA7p5VCEex78W3tW/Dig5M=";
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
