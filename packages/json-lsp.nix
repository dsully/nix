{
  rustPlatform,
  pkg-config,
  openssl,
}:
rustPlatform.buildRustPackage rec {
  pname = "json-lsp";
  version = "0.1.2";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/json-lsp";
    rev = "4a429ba7486aebeb517ac1d1f1bf81c3b9a4ccfb";
  };

  cargoHash = "sha256-eGRtnONWKU0iQRUXD0XCEoFY1mFY5+Y6s0jbQnkmSKg=";
  doCheck = false;

  nativeBuildInputs = [pkg-config];
  buildInputs = [openssl];

  meta = {
    homepage = "https://github.com/dsully/json-lsp";
    mainProgram = pname;
  };
}
