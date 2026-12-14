{
  rustPlatform,
  pkg-config,
  openssl,
}:
rustPlatform.buildRustPackage rec {
  pname = "json-lsp";
  version = "0.1.1";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/json-lsp";
    rev = "ff7c3d6f0a4f0eb35846d8672c3637b0bb1d861b";
  };

  cargoHash = "sha256-SqrAJbK7M/sOFNiR1aMcNNFUs1tqs9PG2+TSCX5rL3I=";
  doCheck = false;

  nativeBuildInputs = [pkg-config];
  buildInputs = [openssl];

  meta = {
    homepage = "https://github.com/dsully/json-lsp";
    mainProgram = pname;
  };
}
