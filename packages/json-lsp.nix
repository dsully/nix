{
  rustPlatform,
  pkg-config,
  openssl,
}:
rustPlatform.buildRustPackage rec {
  pname = "json-lsp";
  version = "0.1.0";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/json-lsp";
    rev = "bd7460f2070ec7bd17d99b28d562a51576fd2e30";
  };

  cargoHash = "sha256-AePYjpMTYDXGOzfqfXcRggJNEYM9LMsyKDUj5lUKhQA=";
  doCheck = false;

  nativeBuildInputs = [pkg-config];
  buildInputs = [openssl];

  meta = {
    homepage = "https://github.com/dsully/json-lsp";
    mainProgram = pname;
  };
}
