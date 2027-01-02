{
  mkUserModule,
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  c = config.colors;
  pager = lib.getExe pkgs.moor;

  # Without a style, moor picks one that suits the terminal background.
  moorStyle = lib.optionalString (c.appearance == "dark") "-style nord ";
in
  mkUserModule {
    name = "pager";

    home = {
      xdg.enable = true;

      home.sessionVariables = {
        BAT_PAGER = "${pager} -no-linenumbers -quit-if-one-screen";
        BAT_THEME = c.name;
        MANPAGER = pager;
        # https://github.com/walles/moor/blob/master/MOUSE.md
        MOOR = "-statusbar bold -no-linenumbers -no-clear-on-exit ${moorStyle}-colors 16M -wrap -quit-if-one-screen -mousemode select";
        PAGER = pager;
      };

      # https://github.com/sharkdp/bat
      programs.bat = {
        enable = true;
        config = {
          style = "plain";
          theme = c.name;
          italic-text = "always";
          map-syntax = [
            ".dockerignore:Git Ignore"
            ".eslintignore:Git Ignore"
            ".eslintrc:JSON"
            ".lua-format:YAML"
            ".luacheckrc:Lua"
          ];
        };

        syntaxes = {
          Just.src = ./bat/syntaxes/Just.sublime-syntax;
        };

        themes = lib.genAttrs ["Foxberry" "Nightberry"] (name: {
          src = inputs.foxberry;
          file = "themes/bat/${name}.tmTheme";
        });
      };
    };
  }
