{
  rustPlatform,
  pkg-config,
  openssl,
}:
rustPlatform.buildRustPackage rec {
  pname = "json-lsp";
  version = "0.1.3";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/json-lsp";
    rev = "1f0227bc6fdf40677860437698e04e012c509f9f";
  };

  cargoHash = "sha256-X2xbwscRrPdJlBOUAbCgWJcCDqsM90DmyfIIDCxIeBU=";
  doCheck = false;

  nativeBuildInputs = [pkg-config];
  buildInputs = [openssl];

  meta = {
    homepage = "https://github.com/dsully/json-lsp";
    mainProgram = pname;
  };
}
