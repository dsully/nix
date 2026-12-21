{
  lib,
  rustPlatform,
  fetchFromGitHub,
  nix-update-script,
}:
rustPlatform.buildRustPackage rec {
  pname = "tkmp";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "tfcace";
    repo = "tkmp";
    rev = "6a810557c8d5f2721c2b50e7d1b020bbd0b54d13";
    hash = "sha256-upk2S5JIgC7jbvsDl6Dp4xLH29TVepxrZYvycuLR+Cs=";
  };

  cargoHash = "sha256-kpLz9KOYtVp9flgL7aUnyQYGTe1LUorG1HYgFt0d1Jc=";
  doCheck = false;

  passthru.updateScript = nix-update-script {};

  meta = {
    description = "Live markdown previewer for Rex: Mermaid diagrams and big-type headings over the kitty graphics protocol";
    homepage = "https://github.com/tfcace/tkmp";
    license = lib.licenses.mit;
    mainProgram = pname;
  };
}
