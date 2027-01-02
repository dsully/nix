{
  config,
  lib,
  userModuleTarget,
  ...
}: let
  # Slots name roles, not hues: black.* and gray.{base,dim} are surfaces, white.* is text,
  # and bright/dim mean more/less prominent, so a light palette inverts them.
  palettes = {
    # https://www.nordtheme.com/docs/colors-and-palettes
    nord = rec {
      name = "Nord";
      appearance = "dark";

      red = {
        base = "#bf616a";
        bright = "#d06f79";
        dim = "#a54e56";
      };
      orange = {
        base = "#d08770";
        bright = "#d89079";
        dim = "#b46950";
      };
      green = {
        base = "#a3be8c";
        bright = "#b1d196";
        dim = "#8aa872";
      };
      yellow = {
        base = "#ebcb8b";
        bright = "#f0d399";
        dim = "#d9b263";
      };
      magenta = {
        base = "#b48ead";
        bright = "#c895bf";
        dim = "#9d7495";
      };
      blue = {
        base = "#81a1c1";
        bright = "#5e81ac";
        dim = "#668aab";
      };
      black = {
        base = "#3b4252";
        bright = "#434c5e";
        dim = "#2e3440";
        dark = "#222730";
      };
      cyan = {
        base = "#8fbcbb";
        bright = "#88c0d0";
        dim = "#69a7ba";
      };
      white = {
        base = "#e5e9f0";
        bright = "#eceff4";
        dim = "#d8dee9";
      };
      gray = {
        base = "#4c566a";
        bright = "#667084";
        dim = "#2b303b";
        text = "#4c566a";
      };

      fg = white.base;
      bg = black.dim;
      cursor = white.dim;
      visual = gray.base;

      blend = {
        red = "#3c3944";
        yellow = "#414348";
        green = "#3a4248";
        turquoise = "#37424e";
        blue = "#384356";
        comment = "#5c6881";
      };

      extra = {
        fzfHl = "#616e88";
        cppIcon = "#95d3af";
        muted = "#8b95a7";
        subtle = "#b4bccb";
      };

      terminal = {
        background = bg;
        foreground = white.dim;
        cursor = white.bright;
        cursorText = bg;
        selectionBackground = white.bright;
        selectionForeground = gray.base;
        ansi = [
          black.base
          red.base
          green.base
          yellow.base
          blue.base
          magenta.base
          cyan.bright
          white.base
          "#596377"
          red.base
          green.base
          yellow.base
          blue.base
          magenta.base
          cyan.base
          white.bright
        ];
      };
    };

    # https://github.com/miskiewiczm/foxberry/blob/main/docs/PALETTE.md
    foxberry = rec {
      name = "Foxberry";
      appearance = "light";

      red = {
        base = "#be525a";
        bright = "#ae444d";
        dim = "#da656d";
      };
      orange = {
        base = "#b15e37";
        bright = "#a25029";
        dim = "#cc7248";
      };
      green = {
        base = "#4e8044";
        bright = "#417338";
        dim = "#619756";
      };
      yellow = {
        base = "#967044";
        bright = "#866035";
        dim = "#ad8455";
      };
      magenta = {
        base = "#986393";
        bright = "#895685";
        dim = "#b077ab";
      };
      blue = {
        base = "#5374b3";
        bright = "#3f79a8";
        dim = "#658acd";
      };
      black = {
        base = "#d8dee9";
        bright = "#d1d6e0";
        dim = "#e5e9f0";
        dark = "#f3f5f9";
      };
      cyan = {
        base = "#36816f";
        bright = "#287f92";
        dim = "#3b95a9";
      };
      white = {
        base = "#3b4252";
        bright = "#2e3440";
        dim = "#3b4252";
      };
      gray = {
        base = "#c9d0dc";
        bright = "#6a7488";
        dim = "#eff2f6";
        text = "#8e97a8";
      };

      fg = white.base;
      bg = black.dim;
      cursor = "#a35e75";
      visual = "#d9bec6";

      # 12% of the accent over bg.
      blend = {
        red = "#e0d7de";
        yellow = "#dcdadb";
        green = "#d3dcdb";
        turquoise = "#cedce5";
        blue = "#d3dbe9";
        comment = "#6a7488";
      };

      extra = {
        fzfHl = "#6a7488";
        cppIcon = "#489784";
        muted = "#6a7488";
        subtle = "#4c566a";
      };

      terminal = {
        background = bg;
        foreground = white.dim;
        inherit cursor;
        cursorText = "#f8f9fb";
        selectionBackground = visual;
        selectionForeground = white.bright;
        ansi = [
          "#3b4252"
          red.base
          green.base
          yellow.base
          blue.base
          magenta.base
          cyan.bright
          "#6a7488"
          "#4c566a"
          red.dim
          green.dim
          yellow.dim
          blue.dim
          magenta.dim
          "#489784"
          "#8e97a8"
        ];
      };
    };

    nightberry = lib.recursiveUpdate palettes.nord rec {
      name = "Nightberry";

      white = {
        base = "#bfc5d2";
        dim = "#bfc5d2";
      };
      gray.text = "#596377";

      fg = white.base;
      cursor = "#c68b9d";
      visual = "#64505f";

      terminal = {
        foreground = fg;
        inherit cursor;
        selectionBackground = visual;
        selectionForeground = "#eceff4";
      };
    };
  };

  palette = palettes.${config.system.theme};
in {
  options = {
    system.theme = lib.mkOption {
      type = lib.types.enum (lib.attrNames palettes);
      default = "nord";
      description = "Palette every themed program uses. Set per host with the factory's `theme` field.";
    };

    colors = lib.mkOption {
      type = lib.types.attrs;
      readOnly = true;
      description = "Palette of `system.theme` - source of truth for all color references, including Neovim's.";
    };
  };

  config =
    {
      # Strip # prefix for tools that want bare hex (vivid, fish themes, etc.)
      colors = palette // {noHash = lib.removePrefix "#";};
    }
    # Read by Neovim (lua/config/highlights.lua) and the pi footer extension.
    // lib.optionalAttrs (userModuleTarget == "home") {
      xdg.configFile."theme/palette.json".text = builtins.toJSON palette;
    };
}
