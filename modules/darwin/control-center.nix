{
  mkSystemModule,
  config,
  lib,
  ...
}: let
  primaryUser = lib.escapeShellArg config.system.primaryUser;
in
  mkSystemModule {
    name = "control-center";

    config = {
      system = {
        # -dict-add merges one key; CustomUserPreferences would replace the whole AppAuthorizationRecords dict.
        # Hides the "System Protection" menu bar icon: https://www.reddit.com/r/MacOSBeta/comments/1y9p0z2/
        activationScripts.userDefaults.text =
          lib.mkAfter
          # bash
          ''
            launchctl asuser "$(id -u -- ${primaryUser})" sudo --user=${primaryUser} -- \
              defaults write com.apple.liveactivitiesd AppAuthorizationRecords \
                -dict-add com.apple.accessibility.AXVisualSupportAgent -bool false
            killall MenuBarAgent 2>/dev/null || true
          '';

        defaults = {
          controlcenter = {
            AirDrop = false;
            BatteryShowPercentage = false;
            Bluetooth = false;
            Display = false;
            FocusModes = false;
            NowPlaying = false;
            Sound = false;
          };

          CustomUserPreferences = {
            "com.apple.systemuiserver" = {
              "NSStatusItem Visible com.apple.menuextra.TimeMachine" = false;
              "NSStatusItem Visible com.apple.menuextra.vpn" = false;

              dontAutoLoad = [
                "/System/Library/CoreServices/Menu Extras/AirPort.menu"
                "/System/Library/CoreServices/Menu Extras/TimeMachine.menu"
              ];
            };
          };
        };
      };
    };
  }
