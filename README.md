# OmaBackup

[![Built for Omarchy](https://raw.githubusercontent.com/tcballard/omarchy-badges/85f859029e236e784e7b05ada6dbe73506d07a91/badges/v1/built-for-omarchy.svg)](https://github.com/tcballard/omarchy-badges)

**We Can Backup Everything of Omarchy.**

Dotfile backup for Omarchy 4 that answers a different question than usual.
Not *"is the backup intact?"* — the `hyprland.conf` from August 2026 was
intact, valid and complete, and useless for exactly that reason once Hyprland
started reading `.lua`. The question is:

> **Does the backup contain the files this system, right now, actually reads?**

And a second one, which decides whether restoring is safe at all:

> **Is this machine on a version OmaBackup knows how to restore onto?**

![OmaBackup panel](screenshots/panel.png)

## Install

```bash
omarchy plugin add https://github.com/brenoperucchi/omabackup --enable
```

That clones the plugin and turns the panel widget on. It does not touch your
backup schedule yet — point it at a git repository and switch the timers on,
either through the panel (**Settings…** → **Backup repository**, which offers
to `git init` an empty folder for you) or directly:

```bash
OMABACKUP_REPO=~/path/to/your/dotfiles ~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup install
```

`install` writes the systemd timers (sync every 15 minutes, push hourly) and
enables them. Nothing runs unattended before this step.

Safe lock acquisition uses Python 3 (`pacman -S python`). If it is absent,
ordinary log appends remain best-effort, while failure coalescing and retention
pruning report that the lock runtime is unavailable; destination changes refuse
to run until the dependency is installed.

## Uninstall

```bash
omarchy plugin remove brenoperucchi.omabackup
```

That removes the panel widget and leaves your schedule, configuration, and
backup repository alone — a widget going away should not take your backups
with it. To also stop everything and remove the local state, do this first,
**before** removing the plugin (it deletes the checkout `omabackup disable`
runs from):

```bash
~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup disable
systemctl --user disable --now omabackup-{sync,push}.{service,timer}
rm -f ~/.config/systemd/user/omabackup-{sync,push}.{service,timer}
systemctl --user daemon-reload

rm -rf ~/.config/omabackup      # OMABACKUP_REPO and other settings
rm -rf ~/.local/state/omabackup # staging and sync bookkeeping
```

None of this touches the backup repository itself or any `dir` destination.
They stay exactly where they are.

## Status

The CLI, scheduler, restore TUI and QuickShell panel are working today.

```bash
./bin/omabackup status     # Omarchy version, restore range, groups
./bin/omabackup collect    # collect the groups into staging
./bin/omabackup verify     # check coverage; --json for programmatic use
./bin/omabackup sync       # collect, scan, publish and verify; --commit commits only if verify passes
./bin/omabackup push       # send to each destination that is due
./bin/omabackup secrets    # accept recipients, drill or restore the secrets group
./bin/omabackup config     # guided settings TUI
./bin/omabackup restore    # guided restore TUI
./bin/omabackup help       # every verb
./test/run.sh              # complete regression suite
```

The QuickShell panel is a client of the CLI. Its Settings and Restore actions
fade the panel out and open the corresponding terminal TUI; the panel never
writes machine configuration or applies a restore itself.

### Configuration and schedules

`omabackup config` is safe to use over SSH or a recovery terminal. It lists
backup folders with numbers, generates a destination name when one is not
provided, explains retention, and offers frequency presets. A script can use
the same contract directly:

![omabackup config](screenshots/config.png)

```bash
./bin/omabackup config set sync-schedule '*/15 * * * *'
./bin/omabackup config set push-schedule '0 * * * *'
./bin/omabackup config show --json
```

Schedules use the familiar five-field crontab form at the interface. The CLI
validates it and converts it to the systemd `OnCalendar` value behind the
scenes. The systemd expression is retained only as diagnostic data, not as a
value the user has to construct.

## How it works

The cycle has four beats, and the first one is not optional:

```
collect -> staging   diff -> against the repo   verify -> coverage + syntax   commit
```

Without `collect` there is no diff for `mode: copy` groups — and a scheduler
that only fires `verify` would never save `shell.json` or `hypr/*.lua`.

### The group manifest

`groups.default.json` describes what gets saved, along three axes:

| axis | values | decides |
|------|--------|---------|
| `mode` | `link` · `copy` · `gen` · `triple` | how to capture it |
| `coupled` | `true` · `false` | whether it is quarantined on an Omarchy outside the restore range |
| `critical` | `true` · `false` | weight in the report |

`link` is for what only you edit (the live file *is* the repo, no sync step).
`copy` is for what Omarchy rewrites. `triple` is for plugins only: a clean git
checkout stores URL + commit, a dirty one also stores the patch, and one
without a remote is copied in full. Without this, staging would grow by 6.6 MB
of code that already lives on GitHub — or lose the local customization.

**A declared field the collector does not implement aborts `collect`.** Failing
loudly is the point: the first three versions silently ignored `exclude`,
`trackedOnly` and `mode: triple`, and staging went from 1.3 MB to 84 MB without
a word.

### Coverage (T1)

The compositor probe resolves the `require` graph starting from the file
Hyprland *says* it loaded, traverses the package's own modules, and demands
coverage only for the user's files. That is how
`~/.local/state/omarchy/toggles/hypr/flags.lua` shows up — live Lua outside
`~/.config/hypr`, which a directory scan would never find.

Deliberate exclusions live in `excluded[]`, each with its reason versioned
alongside. A checker born with a dozen warnings teaches you to ignore it.

### Before a sync publishes

`sync` runs the deny-list scan over what `collect` staged before a single file
is published into your dotfiles repository. A hit refuses the sync, names the
pattern and the file, and clears staging, so the secret never enters the
worktree or your local history. With `--commit`, the commit is scanned again
before any branch moves: the names, directories and contents it adds, read
back from git, and the commit object itself. A file you encrypt with a clean
filter such as git-crypt is judged by its plain text in staging, so a
credential in it is refused; exclude that file in its group or add a justified
exception to `secrets.deny.json`. The scan before a push, below, still runs
over every commit as a second layer.

### Secrets

Files you name in `~/.config/omabackup/secrets/files.json` are encrypted with
[age](https://github.com/FiloSottile/age) before anything else sees them, and
reach the repo only as `secrets/age/<name>.age`. The public keys they are
encrypted for live in `recipients.txt` in the same directory. Keep the private
identities somewhere else, such as a password manager and a printed copy.

```
age-keygen -o identity-a.txt          # store it off this machine, then delete it here
age-keygen -y identity-a.txt >>~/.config/omabackup/secrets/recipients.txt
omabackup secrets accept              # the sync encrypts for exactly these keys
omabackup secrets drill -i identity-a.txt
omabackup secrets restore -i identity-a.txt
omabackup secrets restore -i identity-a.txt --apply --plan-id <id-from-preview>
```

Post-quantum keys (`age1pq1…`) require age 1.3 or later to encrypt and decrypt.
In age 1.4, `age-keygen` started making these keys by default. On age 1.4 or
later, pass `-pq=false` when adding a key to a classic recipients file. Keep
every key in `recipients.txt` the same kind, since age cannot encrypt to both
kinds at once.

```json
{"schemaVersion":1,"files":[{"live":"~/.config/rclone/rclone.conf","name":"rclone.conf"}]}
```

A file must be regular, not a symlink, and at most 1 MiB, and the list holds
at most 1000 files. Encrypted entries and the encrypted index can each be up
to 32 MiB, including their age recipient headers. A collect refuses to run
while another group would also copy one of them in the clear. An identity file
encrypted with `age -p` works with `-i` too, binary or armored (`age -p -a`, the form you can print); age asks
for its passphrase. `restore` prints a preview and its plan ID. Use that ID
with `--apply` to apply the preview. Run the preview again if the plan changes.
To replace a differing file, include `--force` in both commands. Restore writes
only into directories private to you under `~/`, never
inside the backup or under a path another group copies in the clear.

### Before a push

`push` will not send your dotfiles to a GitHub repository that anyone can
read. Right before `git push`, it asks GitHub anonymously about every origin
push URL that names a GitHub repository. A public repository is refused; one
that is not publicly readable is pushed to; and if GitHub cannot be asked
(no network, a rate limit), that push is skipped and retried later rather than
guessed at. The refusal shows up on the `github` destination in the panel and
in `status --json`, and your other destinations still get their bundle. Only
this GitHub check needs `curl`, which every Arch install already has; a
`dir` destination never asks for it.

## Restoring on a new machine

A restore reads one `.tar.zst` bundle. It carries the history, the files and
its own manifest, so it needs nothing else: no network and no GitHub login.

**1. Install the plugin, but do not run `install` yet.** `install` turns on
the timers, and the sync timer runs `sync --commit`. On a fresh machine that
would collect the new defaults and commit them over your backup, and the push
timer would send them on within the hour. Restore first, then point
`OMABACKUP_REPO` at your backup and run `install`.

```bash
omarchy plugin add https://github.com/brenoperucchi/omabackup --enable
alias omabackup=~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup
```

**2. Find a bundle.** A `dir` destination holds them as
`omabackup-<host>-<date>-<time>-<commit>.tar.zst`; take the newest one from
that folder (a USB disk, a NAS mount). If your only destination is `github`,
clone the repository and build one from it. `bundle` prints the path of the
bundle it built:

```bash
git clone <your backup repository> ~/backup
OMABACKUP_REPO=~/backup omabackup bundle
```

**3. Preview.** Without `--apply`, nothing is written:

```bash
omabackup restore ~/path/to/omabackup-<host>-<date>-<time>-<commit>.tar.zst
```

The preview says how this machine compares with the one the backup came from,
and for each group how many files it would write, hold back or only report.
Run `omabackup restore` with no file in a terminal for the same thing as a
menu; it lists the bundles in your `dir` destinations once `omabackup config`
knows where they are, and offers a preview folder
(`~/.local/state/omabackup/restore-preview`) as the default target. To try one
group first, add `--groups terminal,editor`. `--into <folder>` writes
somewhere other than your home.

**4. Apply.** Add `--apply` to the same command. Every file it replaces is
kept under `~/.local/state/omabackup/restore/<time>/replaced`, and the
output says where. Generated lists (installed packages, enabled systemd units)
are not installed for you: the preview names them so you can act on them.

**5. Secrets, if you use them.** The `secrets` group is encrypted and restored
on its own, with your identity, as [Secrets](#secrets) describes.

**6. Turn the schedule back on** with `install`, as in [Install](#install).

### When the Omarchy version differs

The Hyprland config, the shell settings, plugins and Omarchy's own state are
tied to the Omarchy version (`coupled: true` in the manifest). Every bundle
records the versions it can restore those onto, taken from the plugin that
built it (`omabackup status` shows this plugin's range as `restore range`).
On a machine outside that range, the restore applies the other groups and
holds the coupled ones in
`~/.local/state/omabackup/restore/<time>/quarantine` instead of writing them,
because a config written for one version can break the next one (Omarchy 3 to
4 moved Hyprland from `.conf` to `.lua`). Inside the range, a machine that has
moved further than the backup gets the coupled groups but not the old
migration markers, so Omarchy's own migrations still run.

## Design

[`docs/PLAN.md`](docs/PLAN.md) is the living status: where things stand, what's
next, what a fresh session needs to know. [`docs/DESIGN.md`](docs/DESIGN.md) is
the architecture and the review that reshaped it twice. [`docs/CONTEXT.md`](docs/CONTEXT.md)
is the incident that started it all.

## Ideas for later

Not committed to, not scheduled — things worth doing if the need shows up in
practice, gathered from comparing notes with other Omarchy backup plugins
(currently [omarchy-time-machine](https://github.com/jankeesvw/omarchy-time-machine)).

- [ ] GFS-style retention for `dir` destinations (daily/weekly/monthly/yearly
      tiers), instead of just "keep the N newest".
- [ ] A `pre_command` hook that runs before a destination's backup/push, for a
      drive or NAS mount that needs waking up first.
- [ ] Evaluate whole-backup encryption at rest. Today only the `secrets` group
      is encrypted (`age -R`, only the files listed in `files.json`);
      everything else (dotfiles, scripts, git history) is not. Deliberately
      out of scope until a real destination shows up that isn't already under
      the user's physical or account control.

**Suggestions for OmaBackup are welcome.** If you use it, or you looked at
this and thought of something it should do, open an issue.

## Changelog

What changed in each release: [CHANGELOG.md](CHANGELOG.md).

## Related projects

- [OmaSession](https://github.com/brenoperucchi/omasession) — restores live
  application windows and workspaces, complementing OmaBackup's restoration
  of Omarchy dotfiles and configuration.

## License

[MIT](LICENSE)
