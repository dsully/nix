{
  mkUserModule,
  config,
  lib,
  my,
  pkgs,
  ...
}:
mkUserModule {
  name = "copypaste";
  default = false;

  home = {
    home = {
      file = {
        "${config.xdg.binHome}/pbcopy" = {
          force = true;
          source = pkgs.writeShellScript "pbcopy" ''
            exec ${lib.getExe pkgs.osc} copy
          '';
        };

        "${config.xdg.binHome}/xdg-open".source = lib.getExe my.pkgs.magic-opener;
      };
    };
  };
}
