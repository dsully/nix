{
  mkSystemModule,
  config,
  ...
}:
mkSystemModule {
  name = "homebrew";

  config = {
    environment = {
      systemPath = ["${config.homebrew.prefix}/bin"];
    };

    homebrew = {
      enable = true;
      enableFishIntegration = true;

      global.autoUpdate = false;
      greedyCasks = true;

      onActivation = {
        autoUpdate = false;
        upgrade = false;
      };

      brews = [
        "mas"
        "portop"
      ];

      casks = [
        "1password"
        "daisydisk"
        "dash"
        "fastmail"
        "fayazara/tap/screendrop"
        "font-monaspace"
        "font-sf-compact"
        "font-sf-pro"
        "font-sf-mono"
        "font-sf-mono-for-powerline"
        "ifuryst/open-computer-use/open-computer-use"
        "jithin-sabu/tap/purge"
        "little-snitch"
        "mattt/tap/iMCP"
        "monodraw"
        "processspy"
        "raycast"
        "rocket"
        "screendrop"
        "skulkworks/tap/riffle"
        "stay"
        "suspicious-package"
        "syntax-highlight"
        "tower"
        "transmit"
        "yaak"
      ];

      masApps = {
        "1Password for Safari" = 1569813296;
        "AdGap" = 6818434016;
        "Amphetamine" = 937984704;
        "CleanMyKeyboard" = 6468120888;
        "Color Picker" = 1545870783;
        "CotEditor" = 1024640650;
        "Dato" = 1470584107;
        "Hindsight" = 6806331002;
        "Hyperspace" = 6739505345;
        "Itsyhome" = 6758070650;
        "JSONPeep" = 1458969831;
        "Kagi Search" = 1622835804;
        "MarkChart" = 6475648822;
        "Marked" = 6747497179;
        "Netutilus" = 6758589382;
        "One Thing" = 1604176982;
        "Parcel" = 375589283;
        "Patterns" = 429449079;
        "Protego" = 6737959724;
        "Refined GitHub" = 1519867270;
        "Slack" = 803453959;
        "Soulver" = 1508732804;
        "TabLinker" = 6758283574;
        "Telescopo" = 6747908871;
        "TestFlight" = 899247664;
        "Text Lens" = 6743369285;
        "Trackless Links Pro" = 6754613166;
        "TrashMe 3" = 1490879410;
        "Unforgetful" = 6785630295;
        "Userscripts" = 1463298887;
        "wBlock" = 6746388723;
        "Weatherling" = 6813641198;
        "WiFi Signal" = 525912054;
        "WordService" = 899972312;
        "Yoink" = 457622435;
      };

      taps = [
        {
          name = "fayazara/tap";
          trusted = true;
        }
        {
          name = "ifuryst/open-computer-use";
          trusted = true;
        }
        {
          name = "jithin-sabu/tap";
          trusted = true;
        }
        {
          name = "mattt/tap";
          trusted = true;
        }
        {
          name = "skulkworks/tap";
          trusted = true;
        }
        {
          name = "xiaofeng-han/tap";
          trusted = true;
        }
      ];
    };
  };
}
