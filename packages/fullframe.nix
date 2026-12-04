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
    rev = "dea6a409f9069030753787432264ce20fd35d604";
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
