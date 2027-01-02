# rustic

Backups to Backblaze B2 with [rustic](https://rustic.cli.rs/), one repository (bucket) per host.

| Host     | Runs as | Scheduler                          | Config                                             |
| -------- | ------- | ---------------------------------- | -------------------------------------------------- |
| `server` | root    | systemd timers (system-manager)    | `/etc/rustic/rustic.toml`                          |
| `jarvis` | dsully  | launchd agents (home-manager, gui) | `~/Library/Application Support/rustic/rustic.toml` |

Schedules:

- `server`: backup daily, forget monthly, each with up to 1h random delay; missed runs catch up after boot.
- `jarvis`: backup daily at 01:00, forget on the 1st at 02:00; launchd runs missed jobs on wake. Log: `~/Library/Logs/rustic.log`.

## Files

- `modules/cli/rustic/rustic.nix`: shared settings (repo type, forget policy, label/host from the host name) and both schedulers.
- `modules/cli/rustic/excludes.nix`: excludes shared by every host: build output, language and tool caches, editor state.
- `modules/hosts/server/rustic.nix`: server snapshots and their OS- or path-specific excludes.
- `modules/hosts/jarvis/rustic.nix`: jarvis snapshot and its macOS- or path-specific excludes.

## Excludes

rustic does not combine exclude lists: a snapshot's `globs` (or `exclude-if-present`) replaces the `[backup]` list instead of adding to it. The module therefore concatenates them in Nix, so each generated snapshot gets shared excludes + host `[backup]` excludes + its own.

Glob anchoring follows gitignore rules:

- `!node_modules/`: no slash before the last component, matches at any depth.
- `!.cargo/registry/`: slash in the middle, anchored to `/`, so it matches nothing under a home directory.
- `!**/.cargo/registry/`: matches at any depth. Use this form for nested paths in `excludes.nix`.

Put a new exclude in `excludes.nix` unless it only makes sense on one OS (`Library/…`, `/var/lib/apt`) or one machine (`/bits/…`).

## SQLite

Copying a live SQLite file can give a torn copy, and in WAL mode recent commits live only in `-wal`. For each database, pick one:

| Case | Do this |
| --- | --- |
| Valuable, no app backups | List it in `sqlite` (below). |
| App writes its own consistent backups | Exclude the live file and its `-wal`/`-shm`, back up the app's backup dir (e.g. `!/opt/docker/arrmada/arrmada.db*`). |
| Rebuildable (indexes, caches, logs) | Exclude it. |

`sqlite` takes absolute paths:

```nix
modules.users.dsully.rustic.sqlite = ["${homeDir}/.stash/stash-go.sqlite"];
```

For each listed database the module:

- excludes the live file and `<db>-*` from every snapshot;
- adds one snapshot of a staging directory (`/var/lib/rustic/sqlite` on Linux, `~/.local/state/rustic/sqlite` on darwin);
- gives that snapshot a `run-before` hook, `rustic-sqlite-snapshot`, which empties the staging dir and writes a `VACUUM INTO` copy of each database, named after its path with `/` → `_`.

`VACUUM INTO` is transactionally consistent, includes committed WAL content, and writes a compact file, so unchanged data dedups well between runs. `sqlite3` runs as the database file's owner, so any `-wal`/`-shm` it briefly creates is never root-owned. A missing database is skipped with a warning; any other failure aborts that snapshot.

Restore: `rustic restore --filter-paths /var/lib/rustic/sqlite latest:/var/lib/rustic/sqlite /tmp/r`, stop the app, then copy the file over the live database and delete its `-wal`/`-shm`.

## Secrets

All in the 1Password **Services** vault, fetched by opnix:

| Item                         | Fields                                           |
| ---------------------------- | ------------------------------------------------ |
| `B2`                         | `password`, `application_key_id`, `application_key` |
| `B2 Server`, `B2 Jarvis`     | `bucket`, `bucket_id`                            |

The per-host item name is `B2 <Hostname>`, built from `system.hostName`.

opnix writes each field to its own file:

- `server`: `/var/lib/opnix/rustic-<field>`
- `jarvis`: `~/.config/rustic/<field>`

`rustic.toml` reads the password through `password-file`. rustic has no file option for `[repository.options]`, so `rustic-secrets` renders `bucket`, `bucket_id` and the B2 keys into a mode-600 `secrets.toml` beside them, which `rustic.toml` loads via `use-profiles`. The renderer runs:

- `server`: as the `rustic-secrets.service` oneshot, after `opnix-secrets.service`.
- `jarvis`: during `just switch`, after the `onepassword-secrets` activation step.

## Set up server

1. Confirm the `B2` and `B2 Server` items exist with the fields above.

2. Stop the old hand-installed timers:

   ```sh
   sudo systemctl disable --now rustic-backup.timer rustic-forget.timer
   ```

3. Move the old config (it holds plaintext secrets) and remove the old units, which collide with the managed ones:

   ```sh
   sudo mv /etc/rustic/rustic.toml /root/rustic.toml.old
   sudo rm /etc/systemd/system/rustic-{backup,forget}.{service,timer}
   sudo systemctl daemon-reload
   ```

4. Activate: `just system`

5. Check secrets rendered: `systemctl status rustic-secrets` and `sudo ls -l /var/lib/opnix/rustic-secrets.toml`

6. Check the repo opens: `sudo /run/system-manager/sw/bin/rustic snapshots`

7. Check timers: `systemctl list-timers 'rustic*'`

8. Delete the old binary so `sudo rustic` finds the managed one: `sudo rm /usr/local/bin/rustic`

9. Once a scheduled backup succeeds, delete `/root/rustic.toml.old`.

## Set up jarvis

1. Create the B2 bucket and the `B2 Jarvis` item (`bucket`, `bucket_id`).

2. Activate from a shell where `XCODE_SIGN_IDENTITY` is set (fish loads it from 1Password): `just switch`
   - Activation copies rustic to `~/.local/libexec/rustic` and signs it. Without the identity it stays ad-hoc signed and Full Disk Access resets on every rebuild.

3. Grant Full Disk Access once: System Settings → Privacy & Security → Full Disk Access → `+` → Cmd-Shift-G → `~/.local/libexec/rustic`.

4. Initialize the repository (new bucket only): `rustic init`

5. Run a backup now:

   ```sh
   launchctl kickstart gui/$(id -u)/localhost.rustic-backup
   tail -f ~/Library/Logs/rustic.log
   ```

6. Check the result: `rustic snapshots`

## Add a host

1. Create a `B2 <Hostname>` item with `bucket` and `bucket_id`.
2. Add `modules/hosts/<host>/rustic.nix` setting `modules.users.dsully.rustic = { enable = true; settings = { ... }; }`. `settings` is merged over the shared defaults in `rustic.nix`.
3. Import it from the host file: `extraModules` on Linux (system scheduler), `extraHomeModules` on darwin (launchd agent).

## Troubleshooting

- **`rustic` can't find bucket or keys**: `secrets.toml` is missing. On server, check `journalctl -u opnix-secrets -u rustic-secrets`. On jarvis, check that `~/.config/rustic/` has all five field files, then run `just switch` again.
- **`rustic-secrets: <field> contains a quote or backslash`**: the renderer writes TOML basic strings and refuses values it would have to escape. Fix the value in 1Password.
- **jarvis backup skips `~/Library/Mail` or Messages**: Full Disk Access is missing or was reset. Repeat step 3 of jarvis setup.
