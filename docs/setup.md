# Installation and removal

## Requirements

Install `rsync` for collection and sync, and `zstd` for sending backups and working with bundles. Python 3 is required for operations that need safe locking, including destination changes and retention pruning. GitHub's visibility check uses `curl`. The encrypted secrets group uses `age`.

## Install from the Omarchy shell

```bash
omarchy plugin add https://github.com/brenoperucchi/omabackup --enable
```

In the OmaBackup panel, open **Settings → Backup repository** and choose a dedicated Git repository for your backup data. Settings can initialize an empty directory for you. If you use GitHub, choose a private repository for this data. Then open **Automatic backups**, turn them on, and accept the timer setup when prompted.

The plugin installation adds the widget and CLI. Automatic backups start when you enable the user timers. The defaults are a local sync every 15 minutes and a send to configured destinations every hour. See [schedules and destinations](using-omabackup.md#schedules-and-destinations) to change them.

## Set up from a terminal

If you are restoring a reinstalled or new machine, follow the [restore walkthrough](RESTORE.md) before you run this.

Run the CLI from the installed plugin so the timers point at that copy. Use an existing dedicated Git repository for the terminal setup.

```bash
OMABACKUP_REPO=/path/to/your/backup-repo \
  ~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup install
```

## Remove the plugin

Disable OmaBackup before removing the checkout that its services use.

```bash
~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup disable
omarchy plugin remove brenoperucchi.omabackup
```

The plugin command removes the widget and checkout. If you also want to clear the local setup, review the [user units](../systemd/README.md) and the contents of `~/.config/omabackup` and `~/.local/state/omabackup` before removing them. The backup repository and destination folders are separate from those paths.
