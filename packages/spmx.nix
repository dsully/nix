{
  lib,
  pkgs,
}:
pkgs.stdenv.mkDerivation rec {
  pname = "spmx";
  version = "0.2.11";

  src = pkgs.fetchurl {
    url = "https://github.com/LuisRibeiroo/spmx/releases/download/v${version}/spmx-macos-universal.tar.gz";
    hash = "sha256-W8emxIV7tirPQtqHzh194ypx8QRkFNgA+bFqlwyDlHk=";
  };

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  sourceRoot = ".";

  installPhase = ''
    runHook preInstall

    install -m755 -D ${pname} $out/bin/${pname}

    runHook postInstall
  '';

  meta = {
    description = "Global APFS copy-on-write store and transparent shims for Swift Package Manager";
    homepage = "https://github.com/LuisRibeiroo/spmx";
    license = lib.licenses.mit;
    mainProgram = pname;
    platforms = lib.platforms.darwin;
  };
}
