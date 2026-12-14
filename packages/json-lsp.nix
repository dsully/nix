{
  rustPlatform,
  pkg-config,
  openssl,
}:
rustPlatform.buildRustPackage rec {
  pname = "json-lsp";
  version = "0.1.4";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/json-lsp";
    rev = "9b486775a43cd04f2659fbb3d0bd9aacf5e7381f";
  };

  cargoHash = "sha256-6ITPEUhlybtzF1WOSH+vp/RTlogIFjuyH11YOvX4EVw=";
  doCheck = false;

  nativeBuildInputs = [pkg-config];
  buildInputs = [openssl];

  meta = {
    homepage = "https://github.com/dsully/json-lsp";
    mainProgram = pname;
  };
}
