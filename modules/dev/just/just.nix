{
  mkUserModule,
  pkgs,
  ...
}:
mkUserModule {
  name = "just";

  home = {
    home.packages = [pkgs.just];
    xdg.configFile."just/recipes".source = ./recipes;
  };
}
