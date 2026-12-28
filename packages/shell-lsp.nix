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
    rev = "90e9a558ce17b54f6ca2687d64484d9f6bd20da5";
    hash = "sha256-CWo1oq6CLlx3WauxcA9T9OFFqnQYXCDWwIvVg2M1plc=";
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
