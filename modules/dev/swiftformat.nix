{
  lib,
  mkUserModule,
  pkgs,
  ...
}:
mkUserModule {
  name = "swiftformat";

  home = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    home.packages = [pkgs.swiftformat];

    home.file.".swiftformat".text = ''
      --swift-version 6.4
      --indent 4
      --indent-case true
      --ifdef no-indent
      --max-width 120
      --trailing-commas always
      --else-position same-line
      --wrap-arguments before-first
      --wrap-parameters before-first
      --wrap-collections before-first
      --ranges no-space
      --func-attributes prev-line
      --type-attributes prev-line
      --line-between-guards true
      --enable blankLinesAfterGuardStatements
      --disable blankLinesBetweenChainedFunctions
    '';
  };
}
