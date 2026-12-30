# Using OmaBackup

The panel shows coverage findings, recent activity, backup groups, and destinations. Use **Check again** to refresh coverage or **Back up now** to run a backup. **Settings** and **Restore** open guided tools in a terminal.

![OmaBackup panel](../screenshots/panel.png)

## Commands

Run these from the plugin checkout, or use the installed path from the [setup guide](setup.md#set-up-from-a-terminal).

```bash
./bin/omabackup status
./bin/omabackup verify --json
./bin/omabackup collect
./bin/omabackup sync --commit
./bin/omabackup push
./bin/omabackup config
./bin/omabackup restore
./bin/omabackup remote accept
./bin/omabackup help
```

`collect` builds staging. `sync --commit` updates the local backup repository and commits a verified change. `push` sends to the destinations that are due. See [backup groups and verification](backup-coverage.md) for the checks between those steps.

## Schedules and destinations

In **Settings**, use **Backup schedule** for local sync and **Send schedule** for destinations. The CLI also accepts five-field crontab expressions and converts them to systemd calendar entries.

```bash
./bin/omabackup config set sync-schedule '*/15 * * * *'
./bin/omabackup config set push-schedule '0 * * * *'
./bin/omabackup config show --json
```

![OmaBackup settings in a terminal](../screenshots/config.png)

A Git destination sends commits to the backup repository's `origin`. Use **Backup folders** to write compressed bundles to a directory, such as a mounted external drive or NAS. OmaBackup sends to folders through the filesystem. A cloud-synced directory uses your existing sync client.

OmaBackup checks recognized GitHub push URLs for public visibility. It skips that destination if a repository is public or the visibility check cannot finish. Check the destination in the panel or `status --json` for the reason. Folder destinations can still receive their bundles.

An origin on any other host, such as a NAS over SSH or a self-hosted forge, is refused until you accept it:

```bash
./bin/omabackup remote accept
./bin/omabackup push github
```

`remote accept` records the exact fetch and push URLs of origin, without user names or passwords from HTTPS addresses, in `~/.local/state/omabackup/push-trust.json`. If either URL changes, you have to accept again. Accepting means you chose this remote. It does not prove that the remote is private. An origin that is a local path, such as a mounted NAS or an external disk, needs no acceptance.

## Restore from a bundle

Open **Restore** in the panel or run `./bin/omabackup restore` for the guided terminal flow. To preview a specific bundle directly, pass its path. Inspect the preview before applying it. For a reinstalled or new machine, follow the [restore walkthrough](RESTORE.md).

```bash
./bin/omabackup restore /path/to/backup.tar.zst
./bin/omabackup restore /path/to/backup.tar.zst --apply
```

Each bundle declares the Omarchy versions its version-sensitive files support. Outside that range, restore quarantines those files for inspection and keeps them out of their live locations. A forward restore can also hold back migration markers. See the preview for the action on each item.

Package lists, enabled user units, and upstream plugin references and patches appear as reports. Use them to reinstall packages, re-enable units, or rebuild plugin checkouts. Local plugin copies can be restored as files on compatible targets. The preview also reports encrypted secrets. Recover them [separately](secrets.md#recover-secrets-from-a-bundle).
