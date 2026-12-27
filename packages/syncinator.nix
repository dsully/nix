{rustPlatform, ...}:
rustPlatform.buildRustPackage {
  pname = "syncinator";
  version = "0.0.2";

  src = fetchGit {
    url = "git+ssh://git@github.com/dsully/syncinator";
    rev = "4042463909b36cb2ef744a8ba79b5c631e70f605";
  };

  cargoHash = "sha256-c8jm3uHjj23nii2wXW32J3OWye74SJ7i4OpdtRqW3j8=";

  # nixpkgs' cargo-setup-hook sets this, which overrides rusqlite's `bundled` feature.
  preBuild = "unset LIBSQLITE3_SYS_USE_PKG_CONFIG";
  doCheck = false;

  meta = {
    description = "Keeps folders the same on several hosts";
    homepage = "https://github.com/dsully/syncinator";
    mainProgram = "syncinator";
  };
}
