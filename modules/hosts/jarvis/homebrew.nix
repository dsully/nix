{
  homebrew = {
    onActivation = {
      cleanup = "check";
      extraFlags = [
        "--force"
      ];
    };

    brews = [
      "container"
      "haukesomm/repo/apple-photos-export"
      "ollama"
      "xcodegen"
    ];

    casks = [
      "anylist"
      "boltai"
      "bytemail"
      "chatgpt"
      "cotypist"
      "discord"
      "downie"
      "fission"
      "flectar-mail"
      "google-chrome"
      "iina"
      "insta360-studio"
      "macdive"
      "megasync"
      "mrbizarro-phosphene"
      "ogdesign-eagle"
      "protonvpn"
      "proxyman"
      "quicken"
      "retrobatch"
      "rive-app/tap/rive-cli"
      "serverbuddy"
      "sevi-py/tap/hangtime"
      "signal"
      "sky"
      "superduper"
      "swiftcord"
      "tailscale-app"
      "telegram"
      "twoplus11/tap/openr"
      "unifi-identity-endpoint"
      "whatsapp"
    ];

    masApps = {
      "AVR Control" = 1059512196;
      "AirPlayable" = 6475483628;
      "AutoMounter" = 1160435653;
      "Black Out" = 1319884285;
      "Book Tracker" = 1496543317;
      "Brother P-touch Editor" = 1453365242;
      "Croissant" = 6670288979;
      "Dark Noise" = 1465439395;
      "Darkroom" = 953286746;
      "Discovery" = 1381004916;
      "Draw Things" = 6444050820;
      "FilmNoir" = 1528417240;
      "Flighty" = 1358823008;
      "Globetrotter" = 6469319235;
      "GoPro Quik" = 561350520;
      "HomeBar" = 6761261256;
      "Hyperduck" = 6444667067;
      "Imago" = 6758187147;
      "Infuse" = 1136220934;
      "Ivory" = 6444602274;
      "MetaImage" = 1397099749;
      "Mimoto" = 6739403565;
      "MintFlow X" = 6823225887;
      "OpenVox – Local Voice AI" = 6758789314;
      "PDF Expert" = 1055273043;
      "Panels" = 1236567663;
      "Paprika Recipe Manager 3" = 1303222628;
      "Picview" = 6452016140;
      "Play" = 1596506190;
      "Prime Video" = 545519333;
      "QR Studio" = 6740007834;
      "Reeder" = 6475002485;
      "Rules" = 6461118886;
      "Screens 5" = 1663047912;
      "Secret Inbox" = 6462335670;
      "Sogni" = 6450021857;
      "Strimr" = 6757491271;
      "Thread Doctor" = 6768143718;
      "Tripsy" = 1429967544;
      "Xcode" = 497799835;
    };

    taps = [
      {
        name = "haukesomm/repo";
        trusted = true;
      }
      {
        name = "rive-app/tap";
        trusted = true;
      }
      {
        name = "sevi-py/tap";
        trusted = true;
      }
      {
        name = "twoplus11/tap";
        clone_target = "https://twoplus11.com/brew/tap.git";
        trusted = true;
      }
    ];
  };
}
