{
  mkUserModule,
  perSystem,
  pkgs,
  ...
}:
mkUserModule {
  name = "nix-tools";

  home = {
    home = {
      packages = with pkgs;
        [
          alejandra
          deadnix
          nurl
          statix
        ]
        ++ [
          perSystem.nix-auth.nix-auth
          perSystem.tack.tack
        ];
    };
  };
}
