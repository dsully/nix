{mkDarwinHost}:
mkDarwinHost {
  hostName = "jarvis";

  userConfig = {
    cachix.enable = true;
    codex.enable = true;
    octet.enable = false;
    paste.enable = true;
    pi.enable = true;
    rea.enable = true;
    rex.enable = true;
    rumdl.enable = true;
    ssh.opnixKey.enable = true;
    syncinator.enable = true;
    unifi.enable = true;
    xdg-open-svc.enable = true;
  };

  extraModules = [
    ./jarvis/homebrew.nix
    ./jarvis/system.nix
  ];

  extraHomeModules = [
    ./jarvis/dsully.nix
    ./jarvis/rustic.nix
  ];
}
