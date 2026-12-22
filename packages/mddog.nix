{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  makeFontsConf,
  dejavu_fonts,
  noto-fonts,
  noto-fonts-color-emoji,
  stix-two,
}: let
  # Upstream's Linux font set (its flake.nix). It gives the same GitHub-style
  # rendering on every host, including WSL, which has no desktop fonts.
  fontsConf = makeFontsConf {
    fontDirectories = [
      dejavu_fonts
      noto-fonts
      noto-fonts-color-emoji
      stix-two
    ];
  };
in
  rustPlatform.buildRustPackage {
    pname = "mddog";
    version = "2.0.0";

    src = fetchFromGitHub {
      owner = "qu8n";
      repo = "mddog";
      rev = "a68c648df28ee3dd9dcc7d3656f2764b63bdae58";
      hash = "sha256-udFirTwCqG5IY7sqr9dBoFXeuJ4w9iBd8l+GZyyBncw=";
    };

    cargoHash = "sha256-0JAyoZPju8ML3yhFw1O7+XCYa8X+Y9kg0RvelsJC+QQ=";

    nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [makeWrapper];

    # --set-default keeps a FONTCONFIG_FILE that the caller already set.
    postInstall = lib.optionalString stdenv.hostPlatform.isLinux ''
      wrapProgram $out/bin/mdd --set-default FONTCONFIG_FILE ${fontsConf}
    '';

    # Upstream's flake also disables tests. Its CI runs them with distro fonts
    # and Claude Code installed, and golden-file tests depend on those fonts.
    doCheck = false;

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      HOME="$TMPDIR" $out/bin/mdd --version
      runHook postInstallCheck
    '';

    meta = with lib; {
      description = "Render Markdown in the terminal as a browser shows them, styled like GitHub by default";
      homepage = "https://github.com/qu8n/mddog";
      license = licenses.mit;
      mainProgram = "mdd";
    };
  }
