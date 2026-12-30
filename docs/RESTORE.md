# Restoring on a new machine

Use this after a reinstall or on a new computer. It takes about fifteen
minutes. Type your own values in step 0 (and the file list in step 6 if you
use secrets), and replace `<words in angle brackets>`. Copy the rest as it is.

- **repository**: your backup as a git folder, here `~/backup`.
- **backup folder**: the USB disk or folder that receives backups (commands
  say *destination*).
- **bundle**: one backup file in the backup folder,
  `omabackup-<hostname>-<date>-...tar.zst` (output says *artifact*).

| You have | Steps |
|---|---|
| A USB disk or folder (with or without GitHub) | 0, 1, 2A, 3, 4, 6, 7 |
| GitHub only | 0, 1, 2B, 3, 4, 7 |
| Secrets, and your age identity (a key starting `AGE-SECRET-KEY-`) | add 5, and the secrets part of 6 |
| A different Omarchy version than before | add 4b |
| Plugins you added yourself | add 4c |
| You prefer menus | 0, 1, 2, the menus instead of 3 and 4 (at the end), then 6 and 7 |

`.age` files in `~/backup/secrets/age` but no identity? Skip step 5. Those
files stay encrypted in the backup, untouched.

## 0. Write down where your things are

Open a terminal. Change the values after `=`, delete lines you do not need,
then paste:

```bash
USB=/run/media/$USER/MyDisk/omabackup             # the folder that holds your bundles
GITHUB_URL=https://github.com/YOU/dotfiles.git    # your GitHub repository
IDENTITY=$XDG_RUNTIME_DIR/identity.txt            # where to put your age identity (only if you used secrets)
```

Check: `ls "$USB"` shows `omabackup-...tar.zst` files. `ls /run/media/$USER/`
lists the disks that are plugged in.

**If you used secrets**, run this, paste your private age identity from your
password manager, and press Ctrl-D:

```bash
(umask 077; cat > "$IDENTITY")
```

Check: `age-keygen -y "$IDENTITY"` prints a line starting `age1` (missing
`age`? `sudo pacman -S age`). `$XDG_RUNTIME_DIR` is memory, cleared when you
log out. Never put the identity on the disk that holds your backups.

**If you back up to GitHub**, sign in now, even when restoring from USB:
backups go there again later. `https://` URL: `gh auth login` (from
`sudo pacman -S github-cli`). `git@github.com:` URL: your SSH key must be on
this machine. Check:

```bash
git ls-remote "$GITHUB_URL" | head -1    # prints a commit id and HEAD
```

## 1. Install the plugin. Do not run `install` yet.

Skip the first line if you already added the plugin from the Install section.

```bash
omarchy plugin add https://github.com/brenoperucchi/omabackup --enable
alias omabackup=~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup
export OMABACKUP_REPO=~/backup
```

Success looks like `Installed plugin brenoperucchi.omabackup`.

**Do not run `omabackup install` until step 7.** Its timers would save this
machine's Omarchy defaults over your backup, and upload them within the hour.
The panel's Settings and `omabackup config` are safe before `install`.
Already ran it? See [the end](#already-ran-install).

**Keep this terminal window open until step 7. Do not log out.** The alias,
`OMABACKUP_REPO` and the step 0 values exist only here. Lost the window? Paste
step 0, the last two lines above, and the `BUNDLE=` line from step 2 again.

## 2. Get your repository

Choose **A** if you have a USB disk or folder (not sure? A). Choose **B** if
you have none, or your old machine kept pushing to GitHub after its last USB
backup: the newest bundle's name holds its date (`ls -t "$USB" | head -1`),
and your repository's page on GitHub shows the date of the last commit.

```bash
# A: from the USB disk or folder
BUNDLE=$(ls -t "$USB"/omabackup-*.tar.zst | head -1)
mkdir -p ~/backup-unpacked && tar --zstd -xf "$BUNDLE" -C ~/backup-unpacked
git clone ~/backup-unpacked/repo.bundle ~/backup
```

After A, run exactly one of these two:

```bash
# A1: only if you also use GitHub
git -C ~/backup remote set-url origin "$GITHUB_URL"
```

```bash
# A2: only if you do not use GitHub
git -C ~/backup remote remove origin
```

Check: `git -C ~/backup remote -v` shows your GitHub URL (A1) or nothing (A2).

```bash
# B: from GitHub. Do not run this if you ran A.
git clone "$GITHUB_URL" ~/backup
BUNDLE=$(omabackup bundle --json | jq -r .path)
```

Success looks like this: `ls ~/backup` shows your backed-up folders and
`echo "$BUNDLE"` ends in `.tar.zst`. In A, the name has your old machine's
name (if several computers share the folder and it is wrong, set `BUNDLE` by
hand). In B, it is letters and numbers under
`~/.local/state/omabackup/bundles/`. That is normal.

## 3. Preview

```bash
omabackup restore "$BUNDLE"
```

Nothing is written yet.

- `→` a file to restore. The first word is its **group** (`terminal`,
  `editor`, `compositor`, ...).
- `·` a list to read. Any `·` on the line under "from Omarchy" is fine, for
  example `this machine has fewer migrations than the backup`.
- `⊘` ... `(coupled, not applied)`: held back because the Omarchy version
  differs. Not lost; step 4b brings it back.
- `!` on that line: a different Omarchy version. Do step 4b after step 4.
  The check still works in B, where the line shows this machine's version.
- `secrets` lines matter only for step 5. `~/.local/state/omarchy/migrations`
  files are normal.

Check: your files are listed and there is no `!` (or you will do 4b).

Optional: **only some groups**: add `--groups terminal,editor` here and in
step 4 (read "Before you turn backups on" in step 7 first). **Look first**:
`omabackup restore "$BUNDLE" --into ~/restore-check --apply` writes only into
`~/restore-check`, not your home, even though it prints a "replaced" folder.
Compare with `diff -r ~/restore-check/.config ~/.config` (`Only in ~/.config`
lines are normal), then `rm -r ~/restore-check`. `--into` is only for looking.

## 4. Restore

This replaces files that differ, after saving the old versions.

```bash
omabackup restore "$BUNDLE" --apply
```

Used `--groups` in step 3? Use it here too:
`omabackup restore "$BUNDLE" --groups terminal,editor --apply`. Do not use
the command the preview prints at its end: it leaves `--groups` out.

Success looks like `✓ restored <N> files` and `what was replaced is at
~/.local/state/omabackup/restore/<time>/replaced`.

**To undo**, put in the `<time>` folder name it printed:

```bash
# ONLY to undo step 4
cp -a ~/.local/state/omabackup/restore/<time>/replaced/. ~/
```

Files that did not exist before are not in that folder; delete them by hand.

## 4b. Only if the Omarchy version differs

On another version, step 4 holds back `compositor` (Hyprland), `shell`,
`plugins` and `state` (Omarchy 3 to 4 moved Hyprland from `.conf` to `.lua`).
It says `coupled files held at ...`. Compare:

```bash
Q=$(ls -td ~/.local/state/omabackup/restore/*/quarantine | head -1)
diff -r "$Q/compositor/configs/hypr" ~/.config/hypr
```

Lines with `<` are your old file, `>` the new machine's. `Only in
.../quarantine` means the new machine has no such file yet. **Never copy the old `hyprland.lua`
over the new one.** Copy only your own files (`y` at the prompt replaces the
new machine's file):

```bash
cp -i "$Q/compositor/configs/hypr/monitors.lua" ~/.config/hypr/
cp -i "$Q/compositor/configs/hypr/bindings.lua" ~/.config/hypr/
```

Add these at the end of `~/.config/hypr/hyprland.lua` if missing:

```lua
require("hypr.monitors")
require("hypr.bindings")
```

Move other lines of your own (binds, window rules, autostart, `require`) from
the old `hyprland.lua` to the end of the new one by hand.

Check: `hyprctl reload`, then `hyprctl configerrors` prints nothing. On errors,
remove what you added, `hyprctl reload`, and move settings by hand from
`$Q/compositor/configs/hypr`, a few lines at a time.

- Shell settings: your old ones are in `$Q/shell/configs/omarchy/shell.json`.
  Set them again in Omarchy's settings, or edit `~/.config/omarchy/shell.json`
  by hand. Do not copy the old one over it.
- Theme: `cat "$Q/state/state/omarchy/current/theme.name"`, then choose it in
  Omarchy's menu.
- Never copy from `$Q/state/state/omarchy/migrations`: Omarchy would skip
  new updates.

This release restores these groups only onto Omarchy 3 and 4. Backups you
make on Omarchy 5 say `restore range: 3.*, 4.*` in `omabackup status`, so a
later restore holds them back the same way. `$Q` stays
until you delete it.

## 4c. Plugins (by hand)

```bash
cat ~/backup/lists/omarchy-plugins.txt
```

Skip `brenoperucchi.omabackup` and its patch. Add the others with
`omarchy plugin add`. For a plugin you had changed, apply its patch:

```bash
git -C ~/.config/omarchy/plugins/<plugin> apply ~/backup/patches/omarchy-plugins/<plugin>.patch
```

## 5. Secrets (only if you used them)

Needs `age` (`age --version`; `sudo pacman -S age`). Preview:

```bash
omabackup secrets restore -i "$IDENTITY" --from ~/backup/secrets/age
```

It ends with `Plan ID: <id>`. Put that ID in:

```bash
omabackup secrets restore -i "$IDENTITY" --from ~/backup/secrets/age --apply --plan-id <id>
```

Success looks like `✓ rclone.conf -> ~/.config/rclone/rclone.conf`, one line
per file. Keep the list for step 6. A file that already exists here and
differs is not replaced unless you add `--force` to both commands.

## 6. Set again what the backup does not keep

No backup folder and no secrets? Go to step 7.

**Backup folder** (skip if you added it with the menu):

```bash
omabackup config destination add usb "$USB" 5
```

`5` = keep five bundles with this machine's name; each push deletes this
machine's older ones. Other machines' bundles are left alone. Check: no output,
and `omabackup config show` lists the folder.

**Secrets:** `files.json` needs one `{"live":"...","name":"..."}` entry per
file step 5 printed, and nothing else. In
`✓ rclone.conf -> ~/.config/rclone/rclone.conf`, `name` is `rclone.conf` and
`live` is the path after `->`.

```bash
mkdir -p ~/.config/omabackup/secrets
age-keygen -y "$IDENTITY" >> ~/.config/omabackup/secrets/recipients.txt
cat > ~/.config/omabackup/secrets/files.json <<'JSON'
{"schemaVersion":1,"files":[{"live":"~/.config/rclone/rclone.conf","name":"rclone.conf"}]}
JSON
omabackup secrets accept
```

Success looks like `Accepted 1 recipient(s)`. Used more keys before (an
offline recovery key)? Add each `age1...` as a line in `recipients.txt` before
`secrets accept`. Passphrase on the identity? Use
`age -d "$IDENTITY" | age-keygen -y` instead of `age-keygen -y "$IDENTITY"`.

## 7. Turn backups back on, and check them

**Before you turn backups on.** The first backup replaces, in the repository,
every file you did not restore (`--groups`, or held back in 4b) with this
machine's version. Tag and keep the old one (backups never delete `keep-`):

```bash
git -C ~/backup tag old-machine
cp "$BUNDLE" ~/old-machine.tar.zst
cp "$BUNDLE" "$USB/keep-old-machine.tar.zst"    # only with a USB disk or folder
```

If your repository's origin is on a server other than GitHub (a NAS, your own
forge), run `omabackup remote accept` first. Without it, `push` refuses that
origin.

```bash
omabackup install
omabackup sync --commit
omabackup push
git -C ~/backup push origin old-machine    # only if you use GitHub
```

Success looks like `installed and scheduled`, `0 failure`, `committed`, and
one `sent` per destination (`usb`, `github`). Normal first-sync warnings:
`declared but missing` (an app you do not have here), `never run` (this is
that first run), `never drilled` (the drill below clears it), `link mode not applied yet`, `no live session`, `age: warning ...
future quantum computer`, `nothing to encrypt` (only without step 5), `??`
lines (files only this machine has), and ` M` lines (this machine's version
replaced the old one). ` M secrets/age/...age` is always there: age writes a
different file each time.

**If you used secrets**, `sync` must not say `nothing to encrypt`, and the
drill must show a `✓` for every file step 5 restored:

```bash
omabackup secrets drill -i "$IDENTITY"
```

Success looks like `drill passed`.

Check: `omabackup config show` lists `~/backup`, your folder under "Backup
folders" ("Not configured" if GitHub only), `GitHub: configured` if you use
it, and "Automatic backups: on".

Keep the command and clean up:

```bash
cat >> ~/.bashrc <<'EOF'
alias omabackup=~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup
export OMABACKUP_REPO=~/backup
EOF
rm -rf ~/backup-unpacked
rm -f "$IDENTITY"    # only if IDENTITY is a copy, not your only one
```

Now log out and back in, so everything reads the restored config.

**Later, if you need an old file:**
`git -C ~/backup show old-machine:configs/hypr/hyprland.lua` (a repository
path, not a home path). A whole group: preview with
`omabackup restore ~/old-machine.tar.zst --groups terminal`, then add
`--apply`. On another Omarchy version the four groups from 4b are held back
again; copy them by hand.

## If something is different

### Steps 3 and 4 with the menus

In the same terminal window:

1. `omabackup config`, **2) Backup folders - add a folder**, type the path
   (`echo "$USB"` prints it).
2. `omabackup restore` with no file.
3. Pick the newest bundle with your old machine's name. **1)** looks in a test
   folder, **2) This machine's home** restores.

A `!` line means do 4b. Success line and undo are as in step 4. Skip the
backup-folder block in step 6.

### Already ran `install`?

`omabackup disable`, then `mv ~/backup ~/backup-mistake`, then start again at
step 2. If it already sent a bundle to your backup folder, use the newest one
with the old machine's name. If it already pushed to GitHub, the old files are
in the history (`git log`); restore from your USB bundle if you have one.
