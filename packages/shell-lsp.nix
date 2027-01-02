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
    rev = "6997beea916a9bb1bf39c1fd10e76b51fd82d279";
    hash = "sha256-wRgo1FB+gPDnvTrIz4c1dsjz8NVJOGzl2jH8Mf5TDp8=";
  };

  vendorHash = "sha256-PX7D9rTg5Z64HIEAzyQYCUUoWr19KSB2jwZyYagUsPg=";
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
