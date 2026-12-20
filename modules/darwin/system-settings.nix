{
  mkSystemModule,
  config,
  lib,
  ...
}: let
  primaryUser = lib.escapeShellArg config.system.primaryUser;
in
  mkSystemModule {
    name = "system-settings";

    config.system.activationScripts.userDefaults.text =
      lib.mkAfter
      # bash
      ''
        # A saved tilingState reopens System Settings filling the screen; dropping the key restores the default size.
        # Explicit path: `defaults ... com.apple.systempreferences` reads a stale sandbox container plist instead.
        plist=${lib.escapeShellArg "/Users/${config.system.primaryUser}/Library/Preferences/com.apple.systempreferences.plist"}
        asUser() { launchctl asuser "$(id -u -- ${primaryUser})" sudo --user=${primaryUser} -- "$@"; }
        if asUser defaults read "$plist" "NSWindow Frame Main" 2>/dev/null | grep -q tilingState; then
          asUser defaults delete "$plist" "NSWindow Frame Main"
        fi
      '';
  }
