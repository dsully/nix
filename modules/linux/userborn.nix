# Keeps system-manager's userborn working with nixpkgs' current userborn module.
# Delete this file once numtide/system-manager#626 is fixed (eval then fails with "already declared").
{lib, ...}: {
  # Importing nixpkgs' programs/shadow.nix instead would replace the distro's /etc/login.defs and PAM config.
  options.security.loginDefs.settings = lib.mkOption {
    type = with lib.types; attrsOf ints.u32;
    default = {
      UID_MIN = 1000;
      UID_MAX = 29999;
      GID_MIN = 1000;
      GID_MAX = 29999;
    };
    description = "UID/GID ranges for normal users, as in nixpkgs' programs/shadow.nix.";
  };

  # nixpkgs defaults to /etc, but system-manager's ExecStartPost records the applied config here.
  config.systemd.services.userborn.environment.USERBORN_PREVIOUS_CONFIG =
    lib.mkForce "/var/lib/userborn/previous-userborn.json";
}
