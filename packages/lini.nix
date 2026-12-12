{
  lib,
  rustPlatform,
  fetchCrate,
  nix-update-script,
}:
rustPlatform.buildRustPackage rec {
  pname = "lini";
  version = "1.2.0";

  src = fetchCrate {
    inherit pname version;
    hash = "sha256-A4JGezmZvxVxoEj7KLr2YcYYL3laIZ75457E8WFo/JU=";
  };

  cargoHash = "sha256-dYD+gf9C9NqNRQnr+Z3bS8F+m9csmmjubas555wySyw=";
  doCheck = false;

  passthru.updateScript = nix-update-script {};

  meta = {
    description = "Mermaid-like SVG Language Generator";
    homepage = "https://crates.io/crates/lini";
    license = lib.licenses.mit;
    mainProgram = pname;
  };
}
