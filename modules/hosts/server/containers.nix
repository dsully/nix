# Each entry becomes a `docker-<name>` systemd unit.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # On kernel 7.3, docker-default denies signals to the stacked peer label
  # docker-default//&unconfined, which breaks containers that signal their own
  # processes or threads.
  noAppArmor = ["--security-opt" "apparmor=unconfined"];

  # Applied at every start: overrides what the app saved, removes nothing.
  holyarrsConfig = (pkgs.formats.yaml {}).generate "holyarrs.yaml" {
    version = 1;

    library_folders = [
      {
        path = "/bits/media/movies";
        kind = "movie";
        label = "movies";
      }
      {
        path = "/bits/media/tv";
        kind = "show";
        label = "tv";
      }
    ];

    downloaders = [
      {
        name = "qBittorrent";
        kind = "qbittorrent";
        url = "https://dl.sully.org:443";
        allow_local_network = true;
        category = "movies";
        category_movies = "movies";
        category_shows = "tv";
        own_only = true;
      }
    ];

    settings.naming = {
      rename_on_import = true;
      colon = "remove";
      illegal = "remove";
      folder_pattern = "{Movie.Title}.({year})";
      file_pattern = "{Movie CleanTitle} {(Release Year)} {imdb-{ImdbId}} {edition-{Edition Tags}} {[Custom Formats]}{[Quality Full]}{[MediaInfo 3D]}{[MediaInfo VideoDynamicRangeType]}{[Mediainfo AudioCodec}{ Mediainfo AudioChannels}][{Mediainfo VideoCodec}]{-Release Group}";

      show_rename_on_import = false;
      show_colon = "remove";
      show_illegal = "remove";
      show_folder_pattern = "{Series.Title}";
      season_folders = true;
      season_folder_pattern = "Season.{season_padded}";
      specials_folder = "Specials";
    };
  };
in {
  modules.system.docker = {
    enable = true;

    # Merged into every container; TZ is the same host-wide.
    defaultEnvironment.TZ = "US/Pacific";

    containers = {
      headless-shell = {
        image = "docker.io/chromedp/headless-shell:latest";
        extraOptions = [
          "--network"
          "host"
        ];
      };

      # Host network so it can reach qBittorrent in the VPN namespace and stay bound to 127.0.0.1.
      holyarrs = lib.mkIf config.modules.system.holyarrs.enable {
        image = "docker.io/holyarrs/holyarrs:latest";
        extraOptions = ["--network" "host"] ++ noAppArmor;
        environment = {
          HOLYARRS_ADDR = "127.0.0.1:6262";
          HOLYARRS_CONFIG_FILE = "/config-file/holyarrs.yaml";
          HOLYARRS_ALLOWED_HOSTS = "holyarrs.sully.org,request.sully.org";
          HOLYARRS_TRUSTED_PROXIES = "127.0.0.1";
          # /bits/media/tv is writable only by its owner and media (44).
          PGID = "44";
          PUID = "1000";
          UMASK = "002";
        };
        volumes = [
          # Not under /opt/docker, which rustic excludes from backups.
          "/var/lib/holyarrs:/config"
          "${holyarrsConfig}:/config-file/holyarrs.yaml:ro"
          "/bits/media:/bits/media"
        ];
      };

      network-optimizer = {
        image = "ghcr.io/ozark-connect/network-optimizer:latest";
        extraOptions = ["--network" "host"] ++ noAppArmor;
        environment = {
          BIND_LOCALHOST_ONLY = "false";
          HOST_NAME = "server.sully.org";
          Iperf3Server__Enabled = "false";
          Logging__LogLevel__Default = "Information";
          Logging__LogLevel__NetworkOptimizer = "Information";
          OPENSPEEDTEST_HTTPS = "false";
          OPENSPEEDTEST_HTTPS_PORT = "443";
          OPENSPEEDTEST_PORT = "3005";
          REVERSE_PROXIED_HOST_NAME = "network-optimizer.sully.org";
        };
        volumes = [
          "/opt/docker/network-optimizer/data:/app/data"
          "/opt/docker/network-optimizer/ssh-keys:/app/ssh-keys:ro"
          "/opt/docker/network-optimizer/logs:/app/logs"
        ];
      };

      network-optimizer-speedtest = {
        image = "ghcr.io/ozark-connect/speedtest:latest";
        extraOptions = ["--log-opt" "max-size=10m" "--log-opt" "max-file=3"];
        ports = ["3005:3000"];
        environment = {
          HOST_NAME = "server.sully.org";
          OPENSPEEDTEST_HTTPS = "false";
          OPENSPEEDTEST_HTTPS_PORT = "443";
          OPENSPEEDTEST_PORT = "3005";
        };
      };

      portainer = {
        image = "portainer/portainer-ce:latest";
        ports = [
          "8000:8000"
          "9443:9443"
        ];
        volumes = [
          "/var/run/docker.sock:/var/run/docker.sock"
          "/opt/docker/portainer:/data"
        ];
      };

      scrypted = {
        image = "docker.io/koush/scrypted:latest";
        extraOptions = [
          "--network"
          "host"
          # Keep `docker logs` working, capped at 3 × 10MB.
          "--log-opt"
          "max-size=10m"
          "--log-opt"
          "max-file=3"
          "--device"
          "/dev/dri/card1"
        ];
        volumes = ["/opt/docker/scrypted/volume:/server/volume"];
      };
    };
  };
}
