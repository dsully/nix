{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage rec {
  pname = "magic-opener";
  version = "0.4.0";
  rev = "29e7ecec2e16b43c7ce19ea6cb4989a303f723de";

  src = fetchFromGitHub {
    inherit rev;
    owner = "dsully";
    repo = pname;
    hash = "sha256-2744osw/sMRVsDPPQBG4BQ6BwKihoHQeRbdvYbNBS/E=";
  };

  cargoHash = "sha256-9L0gKoUZZhBKA/lTs+PX4Jaapa+T8udE0VIHoPs8Bjs=";
  doCheck = false;

  meta = {
    description = "A tool for opening the right thing in the right place";
    homepage = "https://github.com/dsully/magic-opener";
    license = lib.licenses.mit;
    mainProgram = "open";
  };
}
