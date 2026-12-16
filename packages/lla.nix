{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeBinaryWrapper,
  installShellFiles,
  pkg-config,
  oniguruma,
  nix-update-script,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "lla";
  version = "0.9.2";

  src = fetchFromGitHub {
    owner = "chaqchase";
    repo = "lla";
    tag = "v${finalAttrs.version}";
    hash = "sha256-9R+5bd0VkLmnrrtkelyf9Zwb7p5u/cDA00CCGiRvWSI=";
  };

  nativeBuildInputs = [
    makeBinaryWrapper
    installShellFiles
    pkg-config
  ];

  buildInputs = [oniguruma];

  env.RUSTONIG_SYSTEM_LIBONIG = true;

  cargoHash = "sha256-TKECUusM1iskaD8bkAlAG5oiPA1dH53WjcWCoffQpnw=";
  cargoBuildFlags = ["--workspace"];
  doCheck = false;

  postInstall = ''
    installShellCompletion completions/{_lla,lla{.bash,.fish}}
  '';

  postFixup = ''
    wrapProgram $out/bin/lla \
      --add-flags "--plugins-dir $out/lib"
  '';

  passthru.updateScript = nix-update-script {};

  meta = {
    description = "Blazing-fast `ls` replacement with superpowers";
    homepage = "https://lla.chaqchase.com";
    license = lib.licenses.mit;
    mainProgram = "lla";
  };
})
