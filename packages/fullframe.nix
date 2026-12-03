{
  rustPlatform,
  sqlite,
  ...
}:
rustPlatform.buildRustPackage rec {
  pname = "fullframe";
  version = "0.1.0";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/fullframe";
    rev = "b29590972c88aef80e9e72ca68bb855021df5422";
  };

  cargoRoot = "server";
  buildAndTestSubdir = "server";

  cargoHash = "sha256-Yi8PBoRsPDdeP5JAbH1uJWkAT3UaOwXkFcDxuqZ5Hq0=";
  doCheck = false;

  buildInputs = [sqlite];

  meta = {
    homepage = "https://github.com/dsully/fullframe";
    mainProgram = pname;
  };
}
