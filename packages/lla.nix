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
  version = "0.9.4";

  src = fetchFromGitHub {
    owner = "chaqchase";
    repo = "lla";
    tag = "v${finalAttrs.version}";
    hash = "sha256-s2gnQbZj7x4dR8R5qq9o0BB4QZmsZRujKRkdEsds85U=";
  };

  nativeBuildInputs = [
    makeBinaryWrapper
    installShellFiles
    pkg-config
  ];

  buildInputs = [oniguruma];

  env = {
    CARGO_PROFILE_RELEASE_LTO = "thin";
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
    RUSTONIG_SYSTEM_LIBONIG = true;
  };

  cargoHash = "sha256-mO3/4vdOPlyVPov1sE0oVB3TwSlCfG2K/d++nO7A820=";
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
