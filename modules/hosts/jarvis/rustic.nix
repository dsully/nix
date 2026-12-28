{config, ...}: let
  homeDir = config.home.homeDirectory;
in {
  modules.users.dsully.rustic = {
    enable = true;
    browseHosts = ["server"];

    # com.apple.data-container-personality xattrs make ~/Library/Containers a 1.2 GB tree blob, rewritten by every snapshot.
    settings.backup.set-xattrs = "no";
    settings.backup.snapshots = [
      {
        sources = ["${homeDir}"];
        one-file-system = true;
        exclude-if-xattr = ["com.apple.metadata:com_apple_backup_excludeItem"];
        globs = [
          "!**/*.photoslibrary/private/com.apple.mediaanalysisd/"
          "!**/*.photoslibrary/resources/caches/"
          "!.TemporaryItems/"
          "!.Trash/"
          "!${homeDir}/.local/share/ubuntu-zfs/kernel/"
          "!${homeDir}/.local/share/ubuntu-zfs/vminit-*.tar.gz"
          "!${homeDir}/.tart/"
          "!${homeDir}/Documents/huggingface/models/"
          "!${homeDir}/Library/Android/sdk/"
          "!${homeDir}/Library/Application Support/**/Cache/"
          "!${homeDir}/Library/Application Support/**/CachedData/"
          "!${homeDir}/Library/Application Support/**/CachedExtensionVSIXs/"
          "!${homeDir}/Library/Application Support/**/Code Cache/"
          "!${homeDir}/Library/Application Support/**/DawnGraphiteCache/"
          "!${homeDir}/Library/Application Support/**/DawnWebGPUCache/"
          "!${homeDir}/Library/Application Support/**/GPUCache/"
          "!${homeDir}/Library/Application Support/**/ScriptCache/"
          "!${homeDir}/Library/Application Support/**/Service Worker/CacheStorage/"
          "!${homeDir}/Library/Application Support/Adobe/Common/Media Cache Files/"
          "!${homeDir}/Library/Application Support/Adobe/Common/Media Cache/"
          "!${homeDir}/Library/Application Support/Signal/update-cache/"
          "!${homeDir}/Library/Application Support/app.cotypist.Cotypist/Models/"
          "!${homeDir}/Library/Application Support/com.apple.container/"
          "!${homeDir}/Library/Application Support/com.apple.idleassetsd/Customer/"
          "!${homeDir}/Library/Application Support/com.apple.wallpaper/aerials/videos/"
          "!${homeDir}/Library/Application Support/com.raycast.macos/node/"
          "!${homeDir}/Library/Application Support/com.raycast.macos/NodeJS/"
          "!${homeDir}/Library/Application Support/coreMLCache/"
          "!${homeDir}/Library/Application Support/Google/GoogleUpdater/"
          "!${homeDir}/Library/Application Support/hatch/env/virtual/"
          "!${homeDir}/Library/Application Support/Jan/data/models/"
          "!${homeDir}/Library/Application Support/JetBrains/Toolbox/apps/"
          "!${homeDir}/Library/Application Support/nomic.ai/GPT4All/"
          "!${homeDir}/Library/Application Support/pdm/venvs/"
          "!${homeDir}/Library/Application Support/pipx/"
          "!${homeDir}/Library/Application Support/Spotify/PersistentCache/"
          "!${homeDir}/Library/Application Support/Syncthing/index-v2/"
          "!${homeDir}/Library/Application Support/Typhoonminigen/Models"
          "!${homeDir}/Library/Biome/"
          "!${homeDir}/Library/Caches/"
          "!${homeDir}/Library/Containers/*/Data/Library/Application Support/**/Cache/"
          "!${homeDir}/Library/Containers/*/Data/Library/Application Support/**/Service Worker/CacheStorage/"
          "!${homeDir}/Library/Containers/*/Data/tmp/"
          "!${homeDir}/Library/Containers/com.amazon.aiv.AIVApp/Data/Library/Saved Application State/com.amazon.aiv.AIVApp~iosmac.savedState/data.data"
          "!${homeDir}/Library/Containers/com.apple.AMPArtworkAgent/Data/Documents/"
          "!${homeDir}/Library/Containers/com.apple.Maps/Data/Maps/ReviewedPlaceCache-wal"
          "!${homeDir}/Library/Containers/com.apple.mail/Data/Library/Mail Downloads/"
          "!${homeDir}/Library/Containers/com.citruslab.Dreamland/Data/Library/Application Support/sd-models/"
          "!${homeDir}/Library/Containers/com.liuliu.draw-things/Data/Documents/Models/"
          "!${homeDir}/Library/Daemon Containers/*/Data/com.apple.kvs/"
          "!${homeDir}/Library/Daemon Containers/*/Data/CompiledModels/"
          "!${homeDir}/Library/Daemon Containers/*/Data/Library/HybridSearch/"
          "!${homeDir}/Library/Developer/CoreDevice/DeviceFS/"
          "!${homeDir}/Library/Developer/CoreSimulator/"
          "!${homeDir}/Library/Developer/Shared/Documentation/"
          "!${homeDir}/Library/Developer/Xcode/*DeviceSupport/"
          "!${homeDir}/Library/Developer/Xcode/DerivedData/"
          "!${homeDir}/Library/Developer/Xcode/DocumentationCache/"
          "!${homeDir}/Library/Developer/XCTestDevices/"
          "!${homeDir}/Library/Google/GoogleSoftwareUpdate/Stats/"
          "!${homeDir}/Library/Group Containers/group.com.apple.icloudMCCKit/"
          "!${homeDir}/Library/Group Containers/group.com.apple.secure-control-center-preferences/"
          "!${homeDir}/Library/HTTPStorages/"
          "!${homeDir}/Library/iTunes/*Software Updates/"
          "!${homeDir}/Library/Logs/"
          "!${homeDir}/Library/Mail/V10/"
          "!${homeDir}/Library/Messages/Attachments/"
          "!${homeDir}/Library/Messages/Caches/"
          "!${homeDir}/Library/Messages/StickerCache/"
          "!${homeDir}/Library/Metadata/CoreSpotlight/"
          "!${homeDir}/Library/Mobile Documents/"
          "!${homeDir}/Library/pnpm/store/"
          "!${homeDir}/Library/Saved Application State/"
          "!${homeDir}/Movies/Infuse/"
          "!${homeDir}/Pictures/Photos Library.photoslibrary/"
          "!${homeDir}/Stuff/"
          "!${homeDir}/Virtual Machines.localized"
          "!Caches/"
          "!DerivedData/"
        ];
      }
    ];
  };
}
