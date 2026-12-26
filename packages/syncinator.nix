{rustPlatform, ...}:
rustPlatform.buildRustPackage {
  pname = "syncinator";
  version = "0.0.1";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/syncinator";
    rev = "d07a7e4b2602c08d51461cb76f9528e86da9001b";
  };

  cargoHash = "sha256-y6gvw16pL+Qvike38DZM99vFF6yett+cEdwASMQoGjk=";

  # nixpkgs' cargo-setup-hook sets this, which overrides rusqlite's `bundled` feature.
  preBuild = "unset LIBSQLITE3_SYS_USE_PKG_CONFIG";
  doCheck = false;

  meta = {
    description = "Keeps folders the same on several hosts";
    homepage = "https://github.com/dsully/syncinator";
    mainProgram = "syncinator";
  };
}
