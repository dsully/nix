{config, ...}: let
  homeDir = "/home/${config.system.userName}";
in {
  modules.users.dsully.rustic = {
    enable = true;
    sqlite = ["${homeDir}/.stash/stash-go.sqlite"];

    settings = {
      global.log-file = "/var/log/rustic.log";

      backup = {
        snapshots = [
          {sources = ["/bits/media/music"];}
          {sources = ["/bits/photos"];}
          {sources = ["/bits/software"];}
          {sources = ["/boot"];}
          {sources = ["/etc"];}
          {
            sources = ["/home"];
            globs = [
              "!${homeDir}/.config/syncthing/"
              "!${homeDir}/dev/src"
              "!${homeDir}/.stash/log"
              "!${homeDir}/.stash/metadata"
              "!${homeDir}/.stash/plugins/env"
              "!${homeDir}/.stash/previews"
              "!${homeDir}/.stash/stash-go.sqlite.*"
              "!/home/linuxbrew"
            ];
          }
          {
            sources = ["/opt"];
            globs = [
              "!/opt/**/cache"
              "!/opt/docker"
              "!/opt/kvm"
              "!/opt/**/*.log"
              "!/opt/**/log"
              "!/opt/**/logs"
            ];
          }
          {
            sources = ["/root"];
            globs = [
              "!/root/.config/borg"
              "!/root/.wine"
              "!/root/mbox"
            ];
          }
          {
            sources = ["/bits/media/torrents"];
            globs = ["!/bits/media/torrents/seeding" "!/bits/media/torrents/scripts/log"];
          }
          {
            sources = ["/var"];
            globs = [
              "!/var/backups"
              "!/var/cache"
              "!/var/crash"
              "!/var/lib/apt"
              "!/var/lib/containers"
              "!/var/lib/docker"
              "!/var/lib/dpkg"
              "!/var/lib/libvirt"
              "!/var/lib/logrotate"
              "!/var/lib/lxcfs"
              "!/var/lib/mlocate"
              "!/var/lib/plocate"
              "!/var/lib/mongodb"
              "!/var/lib/plexmediaserver/Library/Application Support/Plex Media Server/Cache"
              "!/var/lib/plexmediaserver/Library/Application Support/Plex Media Server/Logs"
              "!/var/lib/plexmediaserver/Library/Application Support/Plex Media Server/Media"
              "!/var/lib/plexmediaserver/Library/Application Support/Plex Media Server/Metadata/Albums/"
              "!/var/lib/plexmediaserver/Library/Application Support/Plex Media Server/Metadata/Artists/"
              "!/var/lib/postfix/prng_exch"
              "!/var/lib/prowlarr/logs"
              "!/var/lib/radarr/logs"
              "!/var/lib/prowlarr/Backups"
              "!/var/lib/radarr/Backups"
              "!/var/lib/sonarr/Backups"
              "!/var/lib/snapd"
              "!/var/lib/sonarr/logs"
              "!/var/lib/systemd"
              "!/var/lib/ucf/cache"
              "!/var/lib/unattended-upgrades"
              "!/var/lib/update-notifier"
              "!/var/log"
              "!/var/mail"
              "!/var/tmp"
            ];
          }
        ];
      };
    };
  };
}
