{mkSystemManagerHost}:
mkSystemManagerHost {
  hostName = "zap";

  userConfig = {
    copypaste.enable = true;
    syncinator.enable = true;

    ai.enable = false;
  };

  extraModules = [./zap/system.nix];
}
