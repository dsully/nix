{
  config,
  forPlatform,
  lib,
  mkUserModule,
  pkgs,
  ...
}: let
  inherit (config.system) hostName;

  toml = pkgs.formats.toml {};

  # field -> 1Password item in the Services vault.
  secretItems = let
    hostItem = "B2 ${lib.toSentenceCase hostName}";
  in {
    password = "B2";
    application_key_id = "B2";
    application_key = "B2";
    bucket = hostItem;
    bucket_id = hostItem;
  };

  fields = lib.attrNames secretItems;
  reference = field: "op://Services/${secretItems.${field}}/${field}";

  common = {
    global.log-level = "info";
    repository.repository = "opendal:b2";

    forget = {
      keep-daily = 8;
      keep-weekly = 5;
      keep-monthly = 13;
      keep-yearly = 10;
      prune = true;
    };

    backup = {
      label = hostName;
      host = "${hostName}.sully.org";
      description = "Backup of ${hostName}.sully.org";
      git-ignore = true;
    };
  };

  # rustic takes a snapshot's list instead of [backup]'s when both are set, so concatenate them here.
  mergeExcludes = backup: let
    concat = key: defaults: section: lib.unique (defaults ++ section.${key} or []);
    globs = concat "globs" (import ./excludes.nix) backup;
    present = concat "exclude-if-present" [".nobackup" "CACHEDIR.TAG"] backup;
  in {
    inherit globs;
    exclude-if-present = present;
    snapshots =
      map (snapshot:
        snapshot
        // {
          globs = concat "globs" globs snapshot;
          exclude-if-present = concat "exclude-if-present" present snapshot;
        })
      backup.snapshots or [];
  };

  # A live SQLite file read mid-write can be torn; snapshot each DB with VACUUM INTO instead.
  # sqlite3 runs as the DB's owner so any -wal/-shm it creates never end up root-owned.
  sqliteSnapshot = lib.getExe (pkgs.writeShellApplication {
    name = "rustic-sqlite-snapshot";
    runtimeInputs = [pkgs.coreutils pkgs.sqlite] ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.util-linux;
    text =
      # bash
      ''
        dir=$1
        shift
        umask 077
        mkdir -p "$dir"
        find "$dir" -mindepth 1 -delete

        for db in "$@"; do
          if [[ ! -f "$db" ]]; then
            echo "rustic-sqlite-snapshot: $db missing, skipping" >&2
            continue
          fi

          owner=$(stat -c %u "$db")
          tmp=$(mktemp -d)
          chown "$owner:$(stat -c %g "$db")" "$tmp"
          as_owner=()

          if [[ "$(id -u)" != "$owner" ]]; then
            as_owner=(setpriv --reuid="$owner" --regid="$(stat -c %g "$db")" --clear-groups)
          fi

          "''${as_owner[@]}" sqlite3 -cmd ".timeout 60000" "$db" "VACUUM INTO '$tmp/copy'"

          mv "$tmp/copy" "$dir/''${db//\//_}"
          rm -rf "$tmp"
        done
      '';
  });

  # `prefix` + field is where opnix writes each secret.
  configFile = cfg: {
    prefix,
    sqliteDir,
  }: let
    backup = cfg.settings.backup or {};
    sqlite = lib.optionalAttrs (cfg.sqlite != []) {
      globs = backup.globs or [] ++ lib.concatMap (db: ["!${db}" "!${db}-*"]) cfg.sqlite;
      snapshots =
        backup.snapshots or []
        ++ [
          {
            sources = [sqliteDir];
            hooks.run-before = [
              {
                command = sqliteSnapshot;
                args = [sqliteDir] ++ cfg.sqlite;
              }
            ];
          }
        ];
    };
    generated = toml.generate "rustic.toml" (lib.foldl' lib.recursiveUpdate common [
      cfg.settings
      {
        global.use-profiles = ["${prefix}secrets.toml"];
        repository.password-file = "${prefix}password";
        backup = mergeExcludes (backup // sqlite);
      }
    ]);
  in
    # formats.toml writes every array on one line; taplo expands those past 80 columns.
    pkgs.runCommand "rustic.toml" {nativeBuildInputs = [pkgs.taplo];} ''
      install -m 644 ${generated} $out
      taplo fmt $out
    '';

  # [repository.options] has no *-file variants; this profile merges the values in.
  renderSecrets = lib.getExe (pkgs.writeShellApplication {
    name = "rustic-secrets";
    text =
      # bash
      ''
        umask 077
        trap 'rm -f "$2.tmp"' EXIT
        {
          echo "[repository.options]"

          for field in bucket bucket_id application_key_id application_key; do
            prefix=$1

            if [[ $field == bucket || $field == bucket_id ]]; then
              prefix=''${3:-$1}
            fi

            value=$(<"$prefix$field")

            case "$value" in *[\"\\]*)
              echo "rustic-secrets: $field contains a quote or backslash" >&2
              exit 1
              ;;
            esac

            printf '%s = "%s"\n' "$field" "$value"
          done

        } >"$2.tmp"

        mv "$2.tmp" "$2"
      '';
  });

  linuxPrefix = "/var/lib/opnix/rustic-";

  linuxJob = command: {
    description = "rustic ${command}";
    wants = ["network-online.target"];
    requires = ["rustic-secrets.service"];
    after = ["network-online.target" "rustic-secrets.service"];
    serviceConfig = {
      Type = "oneshot";
      Nice = 19;
      IOSchedulingClass = "idle";
      KillSignal = "SIGINT";
      ExecStart = "${lib.getExe pkgs.rustic} ${command}";
      Environment = ["RUSTIC_JSON_PROGRESS=true" "RUSTIC_PROGRESS_INTERVAL=30s"];
    };
  };

  linuxTimer = {
    AccuracySec = "1m";
    RandomizedDelaySec = "1h";
    Persistent = true;
  };

  homeDir = config.home.homeDirectory;
  darwinPrefix = ".config/rustic/";
  signedRustic = "${homeDir}/.local/libexec/rustic";

  darwinLogDir = "${homeDir}/Library/Logs/rustic";

  # Rustic timestamps only its file logger. Marty also reads stderr for structured errors.
  darwinRun =
    pkgs.writeScript "rustic-run"
    # bash
    ''
      #!/bin/sh
      set -eu
      command=$1
      dir=${lib.escapeShellArg darwinLogDir}
      umask 077
      mkdir -p "$dir/history"
      archive=

      for f in "$dir/$command.log.1" "$dir/$command.jsonl.1" "$dir/$command.timestamped.log.1"; do
        if [ -f "$f" ]; then

          if [ -z "$archive" ]; then
            archive="$dir/history/$(/usr/bin/stat -f %m "$f")"
            mkdir -p "$archive"
          fi

          mv "$f" "$archive/$(basename "$f" .1)"
        fi
      done

      cutoff=$(( $(date +%s) - 30 * 86400 ))

      for run in "$dir/history/"[0-9]*; do
        [ -d "$run" ] && [ ! -L "$run" ] || continue

        stamp=$(basename "$run")

        case "$stamp" in *[!0-9]*) continue ;; esac

        if [ "$stamp" -lt "$cutoff" ]; then

          for job in backup forget; do
            rm -f "$run/$job.log" "$run/$job.jsonl" "$run/$job.timestamped.log"
          done

          rmdir "$run" 2>/dev/null || true
        fi
      done

      for f in "$dir/$command.jsonl" "$dir/$command.log" "$dir/$command.timestamped.log"; do
        if [ -e "$f" ]; then mv -f "$f" "$f.1"; fi
      done

      exec ${lib.escapeShellArg signedRustic} \
        --log-file "$dir/$command.timestamped.log" --log-level-logfile info \
        "$command" >"$dir/$command.jsonl" 2>"$dir/$command.log"
    '';

  # TCC attributes the agent to the exec'd signed binary, not the launcher scripts; grant it Full Disk Access.
  darwinAgent = command: interval: {
    enable = true;
    waitForNixStore = false;
    domain = lib.mkDefault "gui";
    config = {
      Label = "localhost.rustic-${command}";
      ProgramArguments = ["${darwinRun}" command];
      StartCalendarInterval = interval;
      ProcessType = "Background";
      LowPriorityIO = true;
      Nice = 19;
      StandardOutPath = "${homeDir}/Library/Logs/rustic-launchd.log";
      StandardErrorPath = "${homeDir}/Library/Logs/rustic-launchd.log";
      EnvironmentVariables = {
        RUSTIC_JSON_PROGRESS = "true";
        RUSTIC_PROGRESS_INTERVAL = "30s";
      };
    };
  };
in
  mkUserModule {
    name = "rustic";
    default = false;

    extraOptions = {
      browseHosts = lib.mkOption {
        type = lib.types.listOf (lib.types.strMatching "[a-z0-9][a-z0-9-]*");
        default = [];
        description = "Other hosts whose B2 repositories should have browsing profiles on macOS.";
      };

      settings = lib.mkOption {
        inherit (toml) type;
        default = {};
        description = "Host-specific rustic.toml settings, merged over the shared defaults. Secrets come from 1Password.";
      };

      sqlite = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "SQLite databases backed up as VACUUM INTO copies in their own snapshot; the live files are excluded.";
      };
    };

    system = {enabledUsers}:
      forPlatform {
        linux = let
          cfg = (lib.head (lib.attrValues enabledUsers)).rustic;
        in {
          modules.system.opnix = {
            enable = true;
            secrets =
              map (field: {
                path = linuxPrefix + field;
                reference = reference field;
              })
              fields;
          };

          environment = {
            systemPackages = [pkgs.rustic];
            etc."rustic/rustic.toml".source = configFile cfg {
              prefix = linuxPrefix;
              sqliteDir = "/var/lib/rustic/sqlite";
            };
          };

          systemd = {
            services = {
              rustic-secrets = {
                enable = true;
                description = "Render rustic B2 secrets profile";
                wantedBy = ["system-manager.target"];
                requires = ["opnix-secrets.service"];
                after = ["opnix-secrets.service"];
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  ExecStart = "${renderSecrets} ${linuxPrefix} ${linuxPrefix}secrets.toml";
                };
              };
              rustic-backup = linuxJob "backup" // {startAt = "daily";};
              rustic-forget = linuxJob "forget" // {startAt = "monthly";};
            };
            timers = {
              rustic-backup.timerConfig = linuxTimer;
              rustic-forget.timerConfig = linuxTimer;
            };
          };
        };
      };

    home = {cfg, ...}: let
      hosts = lib.unique (lib.remove hostName cfg.browseHosts);
      hostPrefix = host: "${darwinPrefix}hosts/${host}/";
      bucketFields = ["bucket" "bucket_id"];
      hostSecrets = host:
        lib.listToAttrs (map (field: {
            name = lib.toCamelCase "rustic-${host}-${field}";
            value = {
              reference = "op://Services/B2 ${lib.toSentenceCase host}/${field}";
              path = hostPrefix host + field;
            };
          })
          bucketFields);
    in
      lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        home = {
          packages = [pkgs.rustic];

          file =
            {
              "Library/Application Support/rustic/rustic.toml".source = configFile cfg {
                prefix = "${homeDir}/${darwinPrefix}";
                sqliteDir = "${homeDir}/.local/state/rustic/sqlite";
              };
            }
            // lib.listToAttrs (map (host: {
                name = hostPrefix host + "rustic.toml";
                value.source = toml.generate "rustic-${host}.toml" {
                  global.use-profiles = ["${homeDir}/${hostPrefix host}secrets.toml"];
                  repository = {
                    inherit (common.repository) repository;
                    password-file = "${homeDir}/${darwinPrefix}password";
                  };
                };
              })
              hosts);

          activation = {
            rusticSign = lib.hm.dag.entryAfter ["writeBoundary"] (import ../../../lib/signedCopy.nix {
              inherit lib;
              src = lib.getExe pkgs.rustic;
              dst = signedRustic;
              identifier = "org.sully.rustic";
            });

            rusticSecrets =
              lib.hm.dag.entryAfter ["writeBoundary" "onepassword-secrets"]
              # bash
              ''
                prefix=${lib.escapeShellArg "${homeDir}/${darwinPrefix}"}

                if ${lib.concatMapStringsSep " && " (field: ''[ -f "''${prefix}${field}" ]'') fields}; then
                  run ${renderSecrets} "$prefix" "''${prefix}secrets.toml"
                fi
                ${lib.concatMapStringsSep "\n" (host: ''
                    remote=${lib.escapeShellArg "${homeDir}/${hostPrefix host}"}
                    if [[ -f "$remote"bucket && -f "$remote"bucket_id && -f "$prefix"application_key_id && -f "$prefix"application_key ]]; then
                      run ${renderSecrets} "$prefix" "''${remote}secrets.toml" "$remote"
                    fi
                  '')
                  hosts}
              '';
          };
        };

        programs.onepassword-secrets.secrets =
          lib.mergeAttrsList (map hostSecrets hosts)
          // lib.listToAttrs (map (field: {
              name = "rustic" + lib.concatMapStrings (w: lib.toUpper (lib.substring 0 1 w) + lib.substring 1 (-1) w) (lib.splitString "_" field);
              value = {
                reference = reference field;
                path = darwinPrefix + field;
              };
            })
            fields);

        launchd.agents = {
          rustic-backup = darwinAgent "backup" [
            {
              Hour = 1;
              Minute = 0;
            }
          ];
          rustic-forget = darwinAgent "forget" [
            {
              Day = 1;
              Hour = 2;
              Minute = 0;
            }
          ];
        };
      };
  }
