# OmaBackup

[![Built for Omarchy](https://raw.githubusercontent.com/tcballard/omarchy-badges/85f859029e236e784e7b05ada6dbe73506d07a91/badges/v1/built-for-omarchy.svg)](https://github.com/tcballard/omarchy-badges)

OmaBackup backs up selected Omarchy settings to Git and checks whether the Lua files it can trace from Hyprland's configuration are declared in the backup manifest.

## What you can recover

| Area | What OmaBackup saves | What you can recover |
| --- | --- | --- |
| Hyprland and Omarchy | Hyprland configuration, shell settings, toggles, migration markers, workspace layouts, and theme and background selections | Configuration and saved state on a compatible Omarchy version. Restore may hold back migration markers. |
| Omarchy plugins | Upstream URL and commit, a patch for local changes, or a copy of a plugin without a remote | Local plugin files on a compatible version. Use the saved references and patches to rebuild upstream checkouts. |
| Shell, terminals, and editors | Selected Bash, input, terminal, tmux, Starship, Neovim, and OpenCode settings | The saved configuration files. |
| Desktop and scripts | Default app associations, user directory settings, and Git-tracked launchers and scripts | The saved settings, launchers, and scripts. |
| Packages and systemd | Package lists and a list of enabled user units | Inventories for reinstalling packages and re-enabling units by hand. |
| Secrets | Files you explicitly list, encrypted with age | The listed files with a matching age identity and an approved restore preview. |

The table follows the [default manifest](groups.default.json). Symlinks come back as links. To recover their contents, you also need the target files. [The restore walkthrough](docs/RESTORE.md) explains version limits and what a restore leaves for you to do.

## Install

> **Restoring a reinstalled or new machine?** Adding the plugin is safe, but do not run `omabackup install` or turn on automatic backups yet. Either one would save this machine's default files over your backup. Follow the [restore walkthrough](docs/RESTORE.md) instead.

```bash
omarchy plugin add https://github.com/brenoperucchi/omabackup --enable
```

If you have no backup yet, open the widget and choose **Settings → Backup repository** to set up a dedicated Git repository. Then turn on **Automatic backups** and accept the timer setup when prompted. See [installation and removal](docs/setup.md) for terminal setup.

## What's next

| Feature | Status |
| --- | --- |
| Setup check | Planned. A read-only check for repository settings, dependencies, destinations, and timers. [Development plan](docs/PLAN.md#phase-3--setup-doctor-and-stable-problem-contract-p1) |

## Documentation

- [Panel, CLI, schedules, and destinations](docs/using-omabackup.md)
- [Restore on a new or reinstalled machine](docs/RESTORE.md)
- [Encrypted secrets](docs/secrets.md)
- [Backup groups and verification](docs/backup-coverage.md)
- [Design](docs/DESIGN.md) · [Changelog](CHANGELOG.md) · [Releases](https://github.com/brenoperucchi/omabackup/releases)

[OmaSession](https://github.com/brenoperucchi/omasession) reopens application windows and places them on their workspaces.

[MIT License](LICENSE)
