{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage rec {
  pname = "lolcate-rs";
  version = "0.3.2";

  src = fetchFromGitHub {
    owner = "dsully";
    repo = pname;
    rev = "507b9f0b1d52ad56f22a38c26ad790619fa94e78";
    hash = "sha256-7uB7ygNB4kwt4mIM8amB+6buji/lQGk1xPWQRxThy4E=";
  };

  cargoHash = "sha256-3tAmcfNiXe+dmoq6S2yx6pgYvHmrq2t8e/r51hKjySs=";
  doCheck = false;

  meta = {
    description = "Lolcate -- A comically fast way of indexing and querying your filesystem. Replaces locate / mlocate / updatedb. Written in Rust";
    homepage = "https://github.com/dsully/lolcate-rs";
    license = lib.licenses.gpl3Only;
    maintainers = ["dsully"];
    mainProgram = "lolcate";
  };
}
