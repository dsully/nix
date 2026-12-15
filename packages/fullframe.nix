{
  lib,
  rustPlatform,
  sqlite,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "fullframe";
  version = "0.1.0";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/fullframe";
    rev = "cb929d69db56f5dfe593eaffa98373a459132b67";
  };

  cargoRoot = "server";
  buildAndTestSubdir = "server";

  cargoHash = "sha256-0afZ+kC2Vj3x1NJwFZD77fp6knxVM9kXUcCSf+ovEb0=";
  doCheck = false;

  buildInputs = [sqlite];

  meta = {
    homepage = "https://github.com/dsully/fullframe";
    mainProgram = pname;
    platforms = lib.platforms.linux;
  };
}
