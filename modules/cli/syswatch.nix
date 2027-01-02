{
  mkUserModule,
  config,
  lib,
  pkgs,
  ...
}: let
  tomlFormat = pkgs.formats.toml {};

  configFile = tomlFormat.generate "syswatch-config.toml" {
    default_tab = "overview";
    graph_fade = false;
    graph_style = "bars";
    theme =
      if config.colors.appearance == "light"
      then "light"
      else "nord";
    tick_ms = 1000;
    view = "full";
  };
in
  mkUserModule {
    name = "syswatch";

    home = {
      home.packages = with pkgs; [
        syswatch
      ];

      home.file = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        "Library/Application Support/syswatch/config.toml".source = configFile;
      };

      xdg.configFile = lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) {
        "syswatch/config.toml".source = configFile;
      };
    };
  }
