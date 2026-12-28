{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage rec {
  pname = "lolcate-rs";
  version = "0.3.3";

  src = fetchFromGitHub {
    owner = "dsully";
    repo = pname;
    rev = "a4086ef8d0b0ecb00b72cc8b7fcd2d799725c8cf";
    hash = "sha256-Xiubml5MJEdEA6/qI/FwVSlPweFz8cIyftDyamLg4+Q=";
  };

  cargoHash = "sha256-H+raqbI8xInYeObfK4m2GY0yxJap9yOmvZz5ldYLLwI=";
  doCheck = false;

  meta = {
    description = "Lolcate -- A comically fast way of indexing and querying your filesystem. Replaces locate / mlocate / updatedb. Written in Rust";
    homepage = "https://github.com/dsully/lolcate-rs";
    license = lib.licenses.gpl3Only;
    maintainers = ["dsully"];
    mainProgram = "lolcate";
  };
}
