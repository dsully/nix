{mkSystemManagerHost}:
mkSystemManagerHost {
  hostName = "zap";

  userConfig = {
    defaultEnable = false;

    chsh.enable = true;
    copypaste.enable = true;
    dotfiles.enable = true;
    editor.enable = true;
    fd.enable = true;
    fish.enable = true;
    fzf.enable = true;
    git.enable = true;
    home-base.enable = true;
    just.enable = true;
    lla.enable = true;
    pager.enable = true;
    rex.enable = true;
    ripgrep.enable = true;
    ssh.enable = true;
    syncinator.enable = true;
    syncthing.enable = true;
    vivid.enable = true;
    zoxide.enable = true;
  };

  extraModules = [./zap/system.nix];

  extraHomeModules = [
    ./server/rex.nix
    ({pkgs, ...}: {
      home.packages = with pkgs; [
        deadnix
        # The fish `rm` wrapper deletes permanently when `rip` is missing.
        rip2
        statix
      ];
    })
  ];
}
