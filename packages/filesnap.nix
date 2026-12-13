{
  lib,
  rustPlatform,
  fetchFromGitHub,
  nix-update-script,
}:
rustPlatform.buildRustPackage (finalAttrs: rec {
  pname = "filesnap";
  version = "0.5.1";
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "extracurricular-ai";
    repo = "filesnap";
    tag = "v${finalAttrs.version}";
    hash = "sha256-qjcz/ZkjV0h9HyHY4Bag/BoR19WnkTYSjqzuHsBsnQY=";
  };

  cargoHash = "sha256-0p2UpdS5yDmj4oV6FwQFP4642/6/Q8x8pGLux9tXkl4=";

  passthru.updateScript = nix-update-script {};

  meta = {
    description = "Git-free file snapshots and rewind";
    homepage = "https://github.com/extracurricular-ai/filesnap";
    license = lib.licenses.asl20;
    mainProgram = pname;
  };
})
