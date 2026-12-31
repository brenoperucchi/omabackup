# OmaBackup — plan and status

The living document. `CONTEXT.md` is the incident that started this;
`DESIGN.md` is the architecture and the review that reshaped it twice; this
file is where we are right now and what comes next. Update it at the end of
a work session, especially before switching agent or tool (Claude Code,
Codex, a fresh terminal, another machine) — it is what lets a cold session,
regardless of which coding agent is reading it, pick up where the last one
left off. Read this file first, in full, before touching any code.

Last updated: 2026-09-18.

---

## Roadmap

| # | Stage | Status |
|---|-------|--------|
| 0 | Fix `sync.sh`'s plugin-capture bugs in `omarchy-personal` (regression specs first) | **done** |
| 1 | `omabackup` repo created; group manifest; `collect`; `verify` (T1 coverage) | **done** |
| 2 | Normalized diff, `sync` (collect → publish → verify → commit), destinations, systemd timer | **done** |
| 3 | T3 — fast syntax/parse check in a disposable container | not started |
| 4 | `restore` with the version-coupling quarantine (§12.2 of DESIGN.md) | **done** |
| 5 | QML plugin (`Panel.qml`) — coverage, groups, destinations, schedule | **done**, installed live |
| 6 | T4 — visual restore check in a VM (QMP screendump) | **done**, validated 2026-08-29 |

Stages don't have to land in this order — 5 landed before 2 on purpose, to
prove the whole pipe works end to end (CLI → JSON → QML → the real bar) before
building out the destinations. That bet paid off: it caught a live-shell
install path issue (the manifest needed one `bar-widget` kind, not three) and
proved the isolated test harness actually isolates.

---

## Where things stand right now

### Repos

- **`~/Devs/omabackup`** (this repo) — public, GitHub, code only: the CLI, the
  QML plugin, the group manifest, the docs. `git log`: `626a40d` → `2cf9bd1` →
  `f4f3466` → `3c705d5` → `d7f63dc` → `6713239` → `741be00` → `8a329fa` →
  `e6db1c1` → … → `acc9c17` → `30532dd` → `d5e9751` → `58e3bbb` → `bedeea1` →
  `f0732db` → … → `2b57015` → `6981927` → … → `2ab0ae1`, all pushed. 254 specs.
- **`~/Devs/omarchy-personal`** — private, GitHub, the user's actual dotfiles.
  This is `OMABACKUP_REPO`: where `sync` publishes staged content. It is NOT
  where OmaBackup's own code lives — never put backup *data* in the public
  repo, never put OmaBackup *code* in the private one.

### Stage 2 is committed, then corrected

`d7f63dc` landed the stage-2 work. Two rounds of review — Codex via the agent
relay, each finding verified and reproduced here before being fixed — turned up
**fifteen** defects, across five fix commits: `6713239` (collect/publish),
`741be00` (the sync flow), `8a329fa` (the excluded list), `e6db1c1` (paths the
destination repo ignores), `6aa8008` (the second review's seven). 81 specs pass.
See "What the reviews found" below; the short version is that `d7f63dc`'s own
commit message described a flow that could not execute, and that fixing each
silent failure is what exposed the next one.

### The first real `sync --commit` has happened

`omarchy-personal` is at `2d8e526 omabackup: sync 2026-08-24 13:29 UTC`, pushed,
working tree clean. 12 files: shell.json (the bar widget from stage 5), the
package and systemd lists, the plugin manifest, and four JSON files whose only
change is `jq -S` key order — a one-time cost, since both sides are normalized
from here on.

**The ceremony is over.** Later runs are ordinary `sync.sh`-style updates and do
not need a human gate the way that first one did.

Two things that deliberately did *not* go in, both correct:

- `configs/nvim/lazy-lock.json` — the manifest excludes it, and as of `8a329fa`
  the exclusion actually works. It is still *tracked* in `omarchy-personal` from
  the sync.sh era, so it sits frozen at its old committed state. Open question:
  `git rm --cached` it, or leave the stale snapshot?
- Three files under `configs/opencode/` the destination repo ignores — see
  defect 8. They are a real coverage hole, now reported as a warning on every
  sync rather than skipped in silence.

### Destinations: `bundle` and `push` exist, `gdrive` was cut

`ab5d352` built `omabackup bundle`: `git bundle --all HEAD` + `git archive
HEAD` (never the working tree — measured 1.0MB against 66MB, the difference
being untracked caches) + the tool itself + a self-sufficient `manifest.json`,
self-verified by extracting and cloning offline on every build. 416KB on this
machine. Content-addressed at first by HEAD alone; a later round widened the
cache key to HEAD + the tool's own fingerprint + every ref + the manifest's
hash, so a timer firing with nothing new to say — same code, same repo state
— still does no new work, and a tool upgrade with the repo unchanged still
does. `acc9c17` built `push`: destinations
config outside the repo (`~/.config/omabackup/destinations.json`, machine
identity, not project data), per-destination state with epoch-based backoff,
five-rule retention (the sharpest one: refuses to prune any directory missing
an `.omabackup-destination` stamp), and — the gap that mattered most — an
actual `git push`. There had never been one; every push this project made,
including several in this session, was typed by hand.

**`gdrive` as an API-backed destination was cut, not deferred.** DESIGN.md §3
originally listed `rclone copy` to a Drive remote as its own destination type.
Decided against: which storage a backup ends up on beyond git — pendrive,
external disk, NAS, a Drive/Dropbox folder someone else's daemon syncs — is not
this tool's decision to make, and chasing every cloud provider's API is not a
fight worth having. The OS already presents all of those as a path. `dir` is
the one destination type, and it is enough: `push` writes bytes to a path over
the filesystem, the same way regardless of what is mounted there, never over a
network API. A "removable drive" trigger is not a new type either — it is a
`dir` destination whose path is a mount point, fired by udev instead of the
timer. DESIGN.md §1, §3, §4 and §11.4 updated to match.

### The panel is finished, against the mockup

`Panel.qml` now answers the four questions DESIGN.md §1 asked of it. The mockup
is at https://claude.ai/code/artifact/59338df5-c4d4-4ebc-95dd-e107242ae80c —
worth opening before touching the file, since it is the only place the intended
shape is drawn.

| view | state |
|------|-------|
| verification | the findings list, since stage 5 |
| destinations | `cd70fb4` — id, type, last sent, error/backoff |
| schedule | `cd70fb4` + `ebd4bed` — not scheduled, never run, out of date |
| groups | `2ab0ae1` — label, coverage, mode, coupling |

"Estado do Omarchy" is a group row in the mockup, not a section of its own.

Three of the mockup's seven widget states were deliberately **not** built, and
should stay unbuilt unless the reasoning changes:

- **Com alterações** — its premise died when the commit became automatic. There
  is no longer a window in which uncommitted changes sit waiting for review.
- **Enviando** — transient; the panel polls, it does not watch.
- **Aguardando volume** — needs the removable `dir` destination, which does not
  exist because no path has been named to point it at.

**Pré-upgrade** is missing and is worth building, but it is CLI work rather than
QML: the mockup itself records that `omarchy-update` exposes no pre-update hook,
so only a pacman `PreTransaction` hook arrives before the mutation. §4 calls it
the highest-value item in the product. It competes with `restore`, and `restore`
should win — a pre-upgrade backup nobody can restore is worth less.

The panel also gained a state the mockup never had, because it was discovered
after the mockup was drawn: **not scheduled**. `omarchy plugin add` runs no hook,
so a fresh install has no timers at all.

### Three mistakes this project keeps making

Four review rounds have found 45 defects. Nine of them were introduced *while
fixing* another defect, and they sort into three shapes. They are written down
because recognising the shape is faster than rediscovering the instance.

**1. A fact stated twice.** Every duplicated fact eventually drifts, and the
drift is silent because both copies still look right on their own.

- `map_to_repo` repeated a destination the manifest already declared — the
  whole `scripts` group vanished between staging and the repo.
- `git add` carried the pathspec and `git commit` did not — a scoped add and an
  unscoped commit.
- `_dir_is_ours` and `prune_bundles` each described this tool's own filename —
  adding the short sha to one left the other behind, and retention stopped.
- `Persistent=true` and the comment above it described different behaviour.

The fix is never "update both". It is one definition, referenced twice.

**2. An exit status discarded, so "it failed" and "nothing found" become the
same answer.** Four instances of one mistake, three of them in a security gate:

- `git status` failing read as "up to date", exit 0.
- `git grep` with a bad pattern read as "no secrets".
- `git rev-list` on an unreadable repo read as "no commits", read as clean.
- `jq` on an unreadable deny-list read as "no patterns", read as clean.

Command substitution and `mapfile < <(...)` both throw the status away. Capture
it, or state plainly why not caring is safe.

**3. A green spec that never exercises the real path.** Five times, and the
worst of them hid the defect it was written for:

- The suite was 40/40 while `--commit` could not run at all — it tested
  `publish_staging` as a function and never the command a human types.
- The spec for "unrelated work stays out of the commit" edited the working tree
  and never staged, so it passed against the bug it was written for.
- The stamp spec called `prune_bundles` directly, never through the driver that
  defeated it.
- The quoting spec asserted the string contained quotes instead of asking
  systemd whether it accepted the unit.

Drive the CLI. Ask the real system. And when an assertion could only ever pass,
add the case that makes it fail.

### On reviews

Scope them small. A review asking for six areas at once was killed by the
executor's own 600s turn limit and returned nothing; the same target cut to two
files and six concrete questions came back in four minutes with a defect nobody
here would have found — that `git grep <rev>` reads a commit's tree and never
its message, while `git bundle --all` packs both.

Working through the questions written *for* a review, while it runs, has found
about as much as the reviews themselves.

### What the reviews found (read before touching `sync`)

Fifteen defects, all reproduced before being fixed, all now covered by specs.
The lesson worth carrying: the suite was **40/40 green** the whole time, because
it exercised `publish_staging` as a shell function and never the command a human
types. `test/sync.test.sh` exists so that cannot happen again — every spec in
it drives the CLI the way the systemd timer will.

Read the ordering as a chain, not a list. Defects 7 and 8 were not in the first
review: 7 came from reading the diff the corrected tool produced, 8 from defect
5's error checking turning a long silence into a hard stop on the very first
real `--commit`. Defects 9–15 came from a *second* review of the first four fix
commits. Fixing a silent failure is how you find the next one.

And defect 9 is the one to remember: the fix for defect 4 was incomplete in
exactly the way defect 4 itself was, and **the spec written alongside it is what
hid that** — it edited the working tree but never staged, so it passed while
proving nothing. A green spec that does not exercise the real path is worse than
no spec, because it stops anyone from looking.

1. **`--commit` was unreachable, twice over.** The global flag loop killed it
   as an unknown flag; and even past that, the loop `shift`ed every argument
   away, so `cmd_sync "${1:-}"` always received an empty string. The commit
   branch had never once executed. Fixed with a two-level parser: the global
   loop owns only `--json`/`--groups`/`--help` and hands the rest, in order, to
   the command, which owns its own flags. `restore` will need the same shape.
2. **The `scripts` group was collected and then silently dropped.**
   `map_to_repo` refused `.local/bin`/`bin` with a comment claiming collect had
   already written them into the repo — it had not; collect only ever writes
   into staging. The manifest already declared the destinations as
   `trackedRepoPath`; publish now reads that table instead of duplicating one
   entry and refusing the rest.
3. **`verify` never ran on a plain `sync`.** It sat inside the `--commit`
   branch, behind the clean-tree early return — so with defect 1, it had never
   run as part of a sync at all. It now runs on every sync, once, after publish
   and before any commit decision, and a coverage failure exits non-zero even
   without `--commit`. The timer runs with no audience: broken coverage has to
   become a failed unit, not a green backup nobody reads.
4. **`git add -A`** would have swept a human's mid-review edits into a commit
   labelled `omabackup: sync`. `publish_staging` now records exactly the files
   it wrote, and both the dirty check and `git add` are scoped to that list.
5. **No git call was checked.** The script runs `set -uo pipefail` without
   `-e`, so a failed `commit` fell straight through to printing `committed` —
   the one message a backup tool must never print falsely.
6. **"Tracked" meant "present in the directory"** (`find`), not tracked by git.
   Junk in the repo directory pulled its live counterpart in and then
   perpetuated itself. It asks `git ls-files` now, and refuses to guess outside
   a git worktree rather than falling back to the listing.
7. **The manifest-wide `excluded` list never reached rsync.** Its entries are
   full paths (`~/.config/nvim/lazy-lock.json`) and were handed over with only
   the leading `~/` stripped — but rsync matches against the transfer root, so
   under a root of `~/.config/nvim` the pattern `.config/nvim/lazy-lock.json`
   matched nothing. The file the manifest calls "constant diff noise" was backed
   up on every run. A group's own relative `exclude` patterns always worked,
   which is why this hid. Patterns are now built per path, relative to the root
   and anchored.
8. **A path the destination repo ignores was silently never stored.**
   `git add -A` skipped ignored paths without a word. On this machine that is
   three files under `configs/opencode/` — and the loop is worth remembering:
   `~/.config/opencode/.gitignore` is itself backed up, landing inside the
   dotfiles repo where its rules then ignore its own siblings, including the
   copy of itself. Backing the file up is what stops it being stored. They are
   now dropped from the commit *and reported*, never `git add -f`: the
   .gitignore is the user's, and a backup tool does not overrule it. Files the
   repo already tracks are exempt, since ignore rules do not apply to them —
   there is a spec for that specifically.

From the second review (`6aa8008`), on the fixes above:

9. **`git commit` still committed the whole index.** Scoping `git add` was half
   the job: a bare `git commit` commits everything staged, so work the user had
   already `git add`ed rode along under this tool's message. Both calls carry
   the pathspec now. See the note above about the spec that hid this.
10. **`git status`'s exit code was never checked.** A git that fails prints
    nothing, and empty output looks exactly like a clean tree — so any failure
    became "up to date" and exit 0. Specs use a `git` shim that fails on one
    subcommand; it is the only way to make git fail deterministically.
11. **`publish_staging` swallowed write failures** and still ended on its
    success `printf`. It counts them, returns non-zero, and `sync` refuses to
    commit a partial backup.
12. **`--groups` with no value hung the process forever.** `shift 2` with one
    argument left fails, so `$#` never reached zero. It also swallowed the next
    flag as its value, losing `--commit` from `sync --groups --commit`.
13. **`git ls-files` without `-z`** quotes non-ASCII names, so a tracked
    `ação.sh` came back as `"scripts/local-bin/a\303\247\303\243o.sh"` and
    silently stopped being backed up. Not hypothetical in this home directory.
14. **A path both declared and `excluded` was collected in full** — pattern
    translation only covered descendants of the transfer root, so naming the
    root itself was resolved silently in favour of copying.
15. **`find` without `-print0`** in `publish_staging` split a filename
    containing a newline into two paths.

### Bugs found and fixed in the stage-2 pass itself (read before touching `publish_staging`)

1. **Staging must be wiped every `collect`, not accumulated.** The desktop
   group's first (buggy) version staged 63 stray files — every `.desktop`,
   icon `.png`, and `mimeinfo.cache` under `~/.local/share/applications`, not
   just the ones already tracked. Fixing the bug in `map_to_repo` alone was
   not enough: the stale files were still sitting in
   `~/.local/state/omabackup/staging` from the earlier run and `publish`
   dutifully republished them. `cmd_collect` now does `rm -rf "$STAGING"`
   before rebuilding it. Staging represents "what should be backed up right
   now", not a cache.
2. **`trackedOnly` is a per-*path* decision, not a per-*group* one.** The
   `desktop` group mixes a directory that should only pull already-tracked
   names (`~/.local/share/applications`) with plain files that should always
   copy (`mimeapps.list`, `user-dirs.dirs`). A group-level flag broke the
   plain files. Fixed by letting a `paths[]` entry be either a bare string or
   `{"live": "...", "trackedRepoPath": "..."}`; `trackedRepoPath` is what
   `collect_tracked_only` checks membership against, replacing the earlier
   (wrong) assumption that it should be `$OMABACKUP_REPO`'s top level.

### The live plugin install

`brenoperucchi.omabackup` is installed at
`~/.config/omarchy/plugins/brenoperucchi.omabackup/` (via
`omarchy plugin add https://github.com/brenoperucchi/omabackup.git --enable --yes`)
and added to the bar (`omarchy bar move brenoperucchi.omabackup right`). It
resolves the CLI from that same directory's `bin/omabackup` and currently
reports "covered" against this machine. **After pushing a code change here,
reinstalling means re-cloning** — there is no symlink between this working
copy and the installed one. For iteration, prefer the isolated harness (next
section) and only reinstall (`omarchy plugin remove` +
`omarchy plugin add ... --yes`, or `git -C ~/.config/omarchy/plugins/brenoperucchi.omabackup pull`)
when you actually need to see it live.

### The isolated QML test harness

A scratch directory (currently under `/tmp/.../scratchpad/qsharness`, not
checked in) that symlinks `Ui/` and `Commons/` from
`/usr/share/omarchy/shell/` and loads `Panel.qml` behind a stub `bar` object,
run as its own `quickshell -n -p <dir>` process. It exists so QML can be
tested without ever touching the live shell — a QML error can take the whole
`quickshell` process down (bar, dock, menu at once), which is exactly the
failure this harness is built to keep off the real desktop. One did crash
during testing (see DESIGN.md §14): the harness process died, the live shell
never noticed. If it is gone when a new session starts, recreate it — it is
cheap and disposable, not worth version-controlling.

---

### The deny-list scanner is in (§6 closed)

`secrets.deny.json` (versioned, unlike destinations — secret shapes are generic
and §6 wants the exceptions reviewable) + `lib/secrets.sh`, gating `push` for
every destination including `github`, since the git push carries the same commit
the bundle does. It **blocks**, never warns: §6's reasoning was that a leak is
irreversible and a warning nobody reads is lesson #1, and that got stronger once
push became an unattended hourly timer — there is nobody at 03:00 to read one.

Scanned with `git grep` against HEAD, not the working tree: HEAD is exactly what
both destinations send. Nine patterns, each requiring a `reason` (a rule nobody
can justify is a rule somebody forces past). Half the specs are false-positive
cases — a chromium `--password-store` flag, `hide_token_restore`, a variable
reference, an empty default, age ciphertext — because a scanner that fires on
ordinary config teaches you to reach for `--force`, which is the same failure one
step later. Clean against the real 739-file repo.

### It runs by itself now

Both timers are live on this machine: `omabackup-sync` every 15 min
(`sync --commit`), `omabackup-push` hourly. Installed with `omabackup install`,
which is the one manual step that exists and cannot be removed — `omarchy plugin
add` runs no hook from a plugin, deliberately, so the timers can never install
themselves. Which is exactly why *not* being scheduled is a reported state:
`verify` warns `nothing is scheduled to run the backup` and `status --json`
carries `.scheduler.active`. A backup nothing runs is a backup that does not
happen, and that must never be silent.

Measuring to pick the interval paid for itself twice: `sync` took **33.6s**,
of which publish was 27 — one `rsync` spawn per staged file, ~44ms each against
`cp`'s 0.5ms. Now 4.3s. And the same measurement exposed that publish walked
staging with `find -type f`, which excludes symlinks, so every staged link had
been dropped in silence since the beginning.

### Restore exists now

`omabackup restore <artifact.tar.zst>` plans; `--apply` writes. On this machine
the plan is 601 files across ten groups, plus five generated lists it names and
refuses to act on -- restoring a package list means installing software, which
is not a file copy and is not something this tool does on anyone's behalf.

Three things shape it, and all three came out of §12:

- **The artifact's own manifest drives it — with one floor.**
  `tool/groups.default.json` ships inside every bundle for exactly this. A
  restore driven by whatever manifest the machine happens to carry would look
  for groups the artifact never had and place files by rules written after
  it. But an artifact's own `coupled` flag is not trusted DOWNWARD: a later
  review found that an artifact could simply omit `coupled` for a group its
  own `manifest.json` calls coupled — the two are not independent, both
  written by the same build — and restore past quarantine that way. This
  machine's own locally-installed schema, captured before the artifact's copy
  shadows it, is used as a floor: it can push a recognized group's `coupled`
  up to true, never down.
- **The verdict is taken before anything is WRITTEN, and always against THIS
  machine, never `--into`'s target.** This went back and forth: an earlier
  version computed it against `--into`'s target on the reasoning that a
  `--into` restore is "about wherever the restore actually lands," which
  broke the more common use of `--into` worse than the bug it fixed —
  pointing it at an empty scratch directory read as watermark 0, the
  PERMISSIVE case, so previewing what `--apply` would do applied MORE than a
  real restore onto the operator's own machine would have. `version` and
  `channel` are unavoidably the real machine's regardless (`omarchy-version`/
  `omarchy-channel-current` are system commands, not `$HOME`-relative), so
  `--into` was never going to simulate a different Omarchy install, only a
  different destination for one. (The artifact is extracted and verified
  first, which is reading -- the promise is about deciding, not about
  touching disk.) `same` (identical
  watermark: coupled groups and migration markers both apply), `behind`
  (inside the range, this machine has fewer migrations than the backup --
  typically a fresh install with no migrations directory yet: coupled groups
  and markers both apply, matching the schema the config is written for),
  `forward` (inside the range, further along: coupled groups apply, markers do
  not -- `omarchy-migrate` exists to walk that distance), `quarantine`
  (outside the declared range: nothing from the coupled block applies).
  August's failure is refused by construction rather than discovered hours
  later. `behind` is not in DESIGN.md §12.3, which only names `==`, `>`, and
  "outside the range" -- the first version of this file treated `<` as a kind
  of downgrade and quarantined it, which quarantined the PRIMARY recovery
  scenario (new machine, valid backup, same version) with the markers that
  would fix the watermark held inside the very block that got quarantined. A
  second run gave the same verdict forever.
- **Nothing is written unless asked, and what is replaced is kept.** A backup
  that cannot be taken cancels the write. Two restores get separate
  directories -- named by `mktemp` now rather than by the second, since two in
  the same second used to share one and the second would overwrite the
  first's originals in the one place that exists to keep them. A destination
  that resolves outside the target home, once every symlink and `..` in it is
  followed, is refused outright as `escape` -- never written, regardless of
  verdict or group.

`map_to_repo` flattens `trackedRepoPath` groups, so if two declared
directories ever shared a destination, a file there could not be traced home.
Restore detects that and says `ambiguous` instead of guessing, via two
collision maps kept together -- one keyed by repo-side prefix (two groups
naming the same `trackedRepoPath`), one by the expanded live destination (two
DIFFERENT prefixes that both declared the same `live` directory). Neither
subsumes the other: an earlier version had only the first, and lost the
second case -- two distinct repo locations agreeing on one live path printed
as an ordinary `restore` row for the same file, with nothing to catch it. No
group in the shipped manifest triggers either -- `scripts` declares
`~/.local/bin` and `~/bin` with distinct destinations.

### Restore's trust boundary, hardened (2026-08-26/27)

A PoC found `restore` executing an artifact's own embedded `tool/bin/omabackup`
as part of proving it "verifies" -- with the operator's full privileges, in
plan mode, before `--apply`. Full reasoning, the alternatives considered
(sandboxing, signing) and why they were set aside, in DESIGN.md §15. In brief:
restore no longer runs an artifact's embedded binary at all, checked with a
mandatory (no default) `run-embedded` argument threaded through
`_verify_extracted`/`verify_bundle` so a future caller must decide explicitly
rather than inherit a default.

Two independent adversarial review passes on that fix (and each other) then
found, and this session closed, six more:

- A cache-hit reused an artifact from disk without re-proving it, which
  reopened the SAME execution hole through `~/.local/state/omabackup/bundles/`
  instead of a handed-over artifact -- closed with the same `run-embedded`
  parameter, `0` for cache-hit, `1` only for output this exact call just built.
- A tampered CACHED bundle, no longer executed, was still SERVED --
  `verify_bundle`'s data-only checks cannot see a swapped tool with
  recomputed `SHA256SUMS`. Closed with a fifth check specific to cache-hit:
  the cached tool's own fingerprint must match what `$OMABACKUP_ROOT` would
  produce right now.
- `tar -xf <(zstd -dc ...)` discarded zstd's own exit status; a valid frame
  followed by trailing garbage extracted clean. Fixed with a real pipe under
  `pipefail`.
- `groups_ids`/`group_paths` fed a process substitution directly, whose exit
  status is not observable at the `done` that closes it; an unparseable
  manifest read as "nothing to restore" instead of a refusal.
- A missing `coupled` field in the artifact's own bundled schema walked past
  quarantine -- the artifact's `manifest.json` and its `groups.default.json`
  are not independent for an attacker who built both. Fixed with a floor:
  this machine's own installed schema can push a recognized group's `coupled`
  up, never down.
- A non-integer watermark (a stray `junk.sh`, or a manifest field written
  wrong) fell back to `0`, the most PERMISSIVE reading there is. Now refused,
  joining the existing `unreadable` sentinel check, on both the build side and
  the restore side.
- A filename with an embedded tab or newline could inject a second, forged
  TSV row into the plan -- a quarantined file's row split at the newline, and
  the remainder read back as its own `restore` row for the same destination.
  Refused as `escape` at every row-emission site that builds a name from
  `find` output.

Also solved a standing mystery: a commit named just "base" (`142ffb1`) had
appeared on `main`, authored under this repo's own git identity, that nobody
could explain. It was this test suite: dozens of fixtures build a throwaway
repo via `mktemp -d` and then `git -C "$r" commit -qm base` against it, and
`git -C ""` — confirmed directly — does not refuse an empty path, it silently
operates on the CURRENT directory instead. When `mktemp -d` genuinely failed
(the same `/tmp` inode exhaustion already on record above), whatever was
sitting uncommitted in this repo's own working tree got committed for real.
Reproduced a second time, live, while fixing it -- caught before it was ever
pushed. `mktemp` is now overridden as a shell function in `test/run.sh`,
before any spec is sourced, that kills the whole test run (not just its own
subshell -- `exit` alone does not reach past `$(...)`) the moment it fails.

## Immediate next actions

1. **Configure a real `dir` destination**, once there is an actual path to name
   (external disk, NAS mount, a Drive folder synced by something else).
   `~/.config/omabackup/destinations.json` is deliberately still absent: there
   is no path to point it at that would not be invented. `github` works and
   runs hourly meanwhile.
2. **Removable-drive trigger.** A udev rule calling `omabackup push <id>` when a
   `dir` destination's mount point appears (DESIGN.md §4.4). Not a new
   destination type.
3. **T3** (stage 3) remains the next independent verification after the
   configuration surfaces: a syntax check in a disposable container.

### Configuration and the real VM test (design review, 2026-08-29)

Two possible next steps were reviewed after the restore panel was completed:
an editable Settings surface and a real Omarchy/QEMU restore test. They should
remain separate concerns.

The proposed configuration boundary is a CLI-owned `omabackup config` command
with an ANSI/TUI mode for a recovery tty or SSH session. It should validate and
atomically update the existing machine-owned configuration (`env`,
`destinations.json`, and the systemd timer settings), while keeping the public
group manifest and the secret scanner outside the editable settings surface.
The QuickShell panel can later provide a Settings UI by invoking that command
through `Quickshell.Io.Process`; it must not edit those files directly. The
current Config block remains a read-only status summary until that command
exists.

The proposed T4 harness is a persistent, disposable virtual machine: use the
host's QEMU/KVM directly (KVM and OVMF are already available here), build or
refresh one clean golden image, boot a copy-on-write overlay for each run,
forward SSH from QEMU, copy in a real artifact, run `restore --apply` in the
guest, then assert the restored files, Omarchy state, and QuickShell/Hyprland
startup before discarding the overlay. `qcow2` is only the convenient
copy-on-write disk format for that overlay, not a requirement of the test
design. Libvirt, containers, and `systemd-nspawn` remain unnecessary for this
single reproducible graphical-VM workflow; a container can still serve as a
fast CLI-only test later. Reinstalling Omarchy for every run is not part of the
restore test; an optional installer-E2E job can test the ISO or provisioning
path separately. The first manual panel test still happens on the live host,
using a disposable restore target where possible.

### Execution plan: VM first, then configuration surfaces

The order is intentionally based on risk and dependency, not on visual
visibility. The restore path is already implemented but has not yet been
observed end to end on a clean Omarchy. The panel and configuration surfaces
must not become a second source of truth before that path is exercised.

#### 0. Live smoke test — no code

Use the installed panel and a real artifact to walk through overview →
artifacts → target → plan → terminal handoff. First use a disposable target;
record any appearance, scroll, command, or target-selection problem. This is a
human UX check, not a substitute for the VM.

#### 1. T4/QEMU proof of restore — first implementation

Create `test/vm/` with a documented QEMU/KVM runner, a golden Omarchy image,
SSH readiness, artifact transfer, restore execution, assertions, timeout and
cleanup. The normal run boots a copy-on-write overlay and never modifies the
golden image. Its acceptance checks are:

- the guest boots and accepts the test SSH key;
- the real artifact is accepted and `restore --apply` completes;
- expected files and the restore journal exist in the guest;
- the guest's Omarchy state, QuickShell and Hyprland reach the expected state;
- logs and a screenshot are preserved on failure, and the overlay is removed
  after the run.

Creating or refreshing the golden image is a separate, slower operation. An
ISO/installer automation test is optional and must not be coupled to every
restore run.

**Completed 2026-08-29:** the runner and its contract probes now exist in
`test/vm/run.sh`, `test/vm/README.md`, and `test/vm.test.sh`. The runner uses a
strict pinned SSH host key, one absolute deadline, QMP screenshot evidence,
durable restore-journal assertions, archive-aware regular-file/symlink checks,
and live `loginctl`/Wayland/Hyprland checks after SDDM restart. The opt-in
`test/vm/build-golden.sh` follows Omarchy's unattended `cidata` installer
contract to create a fresh unencrypted `qcow2` fixture and provision the SSH
test user. The builder verifies the official ISO checksum, provisions SDDM
autologin, checks the graphical session, powers the guest off cleanly, then
boots the same disk in a fresh QEMU process and repeats the SSH/graphical
checks before accepting it. The contract suite passes its preflight, retry,
pinned-SSH, deadline, archive, graphical-readiness, and QMP-evidence checks,
`qemu-img check` reports no errors on the golden, and the real T4 passed with
the current bundle: 608 files restored,
the one documented absolute symlink escape refused, journal/hash/type checks
clean, QuickShell and Hyprland active with an `omarchy-bar` layer, and a
non-uniform 1280x800 QMP screenshot saved under `~/VMs/omabackup/results/`.
An earlier golden exposed the installer encryption-default issue and was
discarded from acceptance; the final golden was rebuilt without the credential
field that triggered it. The screenshot is retained as human-review evidence;
the automated visual contract is the live compositor, monitor, and
`omarchy-bar` checks rather than a claim that pixel diversity proves the right
desktop. Configuration work can now start.

The builder's cold boot uses a fresh copy of the same OVMF vars template as
the restore runner, so a transient installer NVRAM entry cannot hide a broken
golden. Provisioning SSH calls have an absolute deadline, the host-key file is
swapped only after all builder checks pass, and failed QEMU processes receive a
TERM/KILL cleanup escalation.

#### 2. Configuration contract — design before interface

Define the schema and invariants for machine-owned settings without changing
the public group manifest or the secret deny-list. The initial scope is the
repo path, `dir` destinations, retention, timer intervals, and the enabled
switch. Keep compatibility with the existing `env`, `destinations.json`, and
systemd units; do not introduce a second parallel config format merely to draw
a Settings screen.

The command name is `omabackup config`:

- `omabackup config` opens the interactive ANSI/TUI when attached to a tty;
- `omabackup config show --json` is the read-only machine-readable view;
- explicit subcommands may be added for scripts and future QuickShell calls;
- every mutation validates first, writes atomically, and reports the resulting
  systemd state.

**Completed 2026-08-29:** the contract is implemented in `lib/config.sh`.
`config show --json` is read-only; repo and destination mutations preserve
unrelated environment lines and use atomic mode-600 writes; timer edits accept
simple five-field crontab schedules, translate them to systemd `OnCalendar`,
preserve the rest of each unit, and roll back when daemon reload/restart fails.
The systemd expression is retained only in the diagnostic
`schedules.calendar` JSON field. Unknown destination fields, types, paths, and
retention values are rejected.

#### 3. CLI configuration implementation

Implement and regression-test `config` against temporary homes and stubbed
systemd. It must work over SSH/recovery tty without QuickShell, never source
user-controlled configuration as shell code, preserve unrelated hand edits,
and make invalid or incomplete settings impossible to activate silently.

**Completed 2026-08-29:** `bin/omabackup config` provides `show`, `validate`,
repo/schedule/enabled setters, and destination add/remove. The non-interactive
path is covered against temporary homes and stubbed systemd; the initial
non-interactive regression contract had 45 passing assertions, including
malformed JSON, spaces, atomic preservation, crontab-to-systemd conversion,
invalid schedules, and timer rollback. The complete Config suite now also
covers the interactive TUI.

#### 4. ANSI/TUI implementation

Build the interactive interface on top of the CLI contract, not beside it.
Use plain terminal control/ANSI primitives already available on the base
system; keep a non-interactive path for automation. Test navigation, cancel,
validation failures, spaces in paths, no destination, and disabled timers.

**Completed 2026-08-29:** the TUI is a thin ANSI menu over those same CLI
subcommands, so it shares validation and atomicity instead of duplicating them.
It offers guided minute/hour/day/week choices, shows the resulting crontab,
generates a destination name when the user leaves it blank, lets the user
choose a destination by number or name, and explains retention as “keep the N
newest bundles”. Restore uses the same terminal-owned TUI style: numbered
artifacts, a safe preview target by default, an explicit home confirmation, and
no destination id prompt. It is usable over a recovery tty/SSH session, while
scripts and QuickShell use the explicit non-interactive commands.

#### 5. QuickShell Settings surface

Follow the existing Omarchy network-settings pattern: the panel's Config block
stays a compact read-only summary and gets a `Settings…` action in the fixed
footer. That action opens `omabackup config` in `omarchy-launch-tui`, just as the network panel's
`Custom` option hands DNS configuration to the Omarchy CLI. When the terminal
closes, the panel refreshes `status --json` and shows the new state. QML remains
a client: it does not write config files, run `systemctl`, or reimplement
validation. A full in-panel form is unnecessary unless real use later shows a
specific setting that benefits from inline editing.

**Completed 2026-08-29:** `Panel.qml` has a compact read-only `Current settings`
summary and a `Settings…` action that fades the QuickShell panel before
launching `omarchy-launch-tui` with `omabackup config`; Restore follows the
same handoff with `omabackup restore`, so both are the same terminal-owned ANSI
surface. Machine-action processes have an absolute timeout; the terminal
handoff remains alive for the whole user TUI session and refreshes on exit. The
expanded summary scrolls its rows into the capped panel viewport. The panel's
runtime version comes from the manifest through `status --json`, is shown as
an explicit `OmaBackup 0.2.1` action, and copies only that version to
Quickshell's Wayland clipboard when clicked. The fixed footer keeps `Restore…`
and `Settings…` together, while the body remains ordered as status/actions,
runtime identity, verification/coverage, destinations, and read-only settings.
The headless QML probes cover the handoff lifecycle, clipboard assignment and
layout; the source contract covers the command/app-id wiring, disabled state,
and timeout path; 15 panel assertions pass.

#### 6. Final verification and delivery

Run the complete shell suite, the QML probes, the VM test, and a live reload
only after each reviewable unit is complete. Update this plan with observed VM
results, keep the QEMU harness reproducible, and deploy the panel only after
the CLI and UI tests pass.

**Completed 2026-08-29:** `./test/run.sh` passed with **779 passed, 0
failed**; the focused configuration and panel checks passed with 45 and 15
assertions respectively. The real guest check passed with
`golden-clean.qcow2`, including restore, Omarchy state, QuickShell, and
Hyprland, with screenshot evidence at
`/home/brenoperucchi/VMs/omabackup/results/restore-20260829T220743Z.ppm`.
Two separate attempts against stale/flaky image state timed out before SSH
(one `golden-clean` boot and the old `golden-final-v2` fixture); their serial
evidence is retained by the runner and does not change the successful guest
run above. The active plugin clone was synchronized from this worktree and
reloaded with `omarchy-restart-shell`; checksums, `status --json`, and a
no-op `config` TUI smoke test all passed. The final review closed the timeout,
disabled-button, Settings-label, fade/refresh, and dead in-panel restore
findings, including the correction that prevents a long-lived terminal
session from being mistaken for a timeout and refreshes after a non-zero
launcher exit; the panel now has no `--apply` path of its own. The full
Panel visual click-through remains a desktop-only check because its Omarchy
`qs.Ui` imports are not available to the standalone headless probe; the live
shell reload loaded the plugin without a QML load error, and the focused
geometry/protocol probes passed.

### Follow-up UX correction (2026-08-29)

The first configuration surface exposed raw systemd calendar expressions and
asked for an invented destination id/retention number without explaining the
terms. The first panel handoff also left Settings and Restore visually over
the QuickShell card while the terminal opened, and an expanded summary could
grow below the viewport. This pass moved the user-facing schedule to guided
crontab choices, made destination ids optional and selectable by number,
defined retention as the number of newest bundles to keep, routed Restore and
Settings through the same terminal TUI, delayed the launch until the panel's
fade completes, kept the long-lived terminal handoff outside the
CLI-operation timeout, and scrolls the expanded summary to its rows.
Regression coverage now includes schedule round-tripping,
destination auto-naming/retention, the capped Settings scroll, handoff wiring,
and disabled/timeout source contracts.

### UX requirements round — configuration and restore TUI (2026-08-29)

The next work unit is a user-experience correction, not a new configuration
format. The CLI contract and the QuickShell handoff remain the single source
of truth; this round changes how the terminal surface explains and recovers
from states that are currently too easy to misunderstand.

The screenshot exposed these problems in the current configuration TUI:

- an empty `repo:` value gives no indication whether the repository is missing
  or merely unreadable;
- normal status shows raw systemd `OnCalendar` syntax instead of a schedule a
  person can understand;
- menu labels such as “destination”, “timers” and “previous backups” expose
  implementation terms without explaining their consequence;
- an empty or invalid choice produces `Unknown choice:` and then a
  `Press Enter to continue...` dead end instead of keeping the user in the
  menu;
- the same recovery and cancel behavior is not yet consistent across config
  and restore.

The Restore handoff is also in scope. A reproducible current-state case is:
`omabackup restore` launched through `omarchy-launch-tui` finds no valid bundle,
prints `No valid backup bundles were found.` and exits with status 1; the
terminal launcher then closes its window. The desired behavior is to keep the
user in an actionable OmaBackup TUI state for recoverable conditions (no
destination, no bundle, unreachable destination, invalid selection, or a
failed preview), explaining what happened and offering the next action. The
terminal may close normally only after an explicit quit/cancel or after an
unrecoverable launcher failure has been shown to the user.

The requirements to approve before implementation are:

1. **Status first.** Show explicit values or `Not configured`, never a blank
   field. Use plain labels such as repository, backup folders, backup schedule,
   send schedule, and automatic backups. Raw systemd calendar values belong in
   an optional diagnostic/advanced view only.
   The repository status must also say whether the configured repository has
   an `origin` remote and therefore whether the implicit GitHub destination is
   active. GitHub must remain part of the existing repository/remote model,
   not become a second destination id that can drift from the actual remote.
2. **One predictable menu.** Group actions by intent: repository, backup
   folders, backup schedule, send schedule, restore, and automatic backups.
   `q`/Escape cancel or exit consistently, Enter accepts the documented
   default, and invalid input returns to the same prompt with the valid range.
3. **Guided schedules.** Offer every-N-minutes, hourly, daily, and weekly
   choices with human examples and current-value defaults. Keep custom cron as
   an explicitly advanced option; the backend continues converting it to
   systemd without exposing `OnCalendar` in the normal flow.
4. **Friendly destinations.** Ask for a folder path, generate the internal id
   automatically unless the user deliberately expands advanced options, list
   configured folders by number and readable name, and describe retention as
   “keep the N newest backups”. No user should need to know a destination id
   to add, remove, or select one.
5. **Restore as the same interaction model.** Restore must use the same
   headings, spacing, numbered choices, cancel behavior, error recovery, and
   confirmation language as Settings. “No backups found” must explain how to
   configure a folder or return to the menu; it must not flash a terminal and
   disappear. Target choices must explain preview versus this machine, and the
   destructive home confirmation remains explicit.
6. **Panel handoff.** Settings and Restore keep the existing fade-before-launch
   behavior. When the terminal TUI exits, the panel refreshes status and
   surfaces any non-zero result without leaving a permanently busy or hidden
   state.
7. **Regression contract.** Add permanent tests for empty input, invalid input,
   no repository, no destination, no bundle, unreachable destination, a failed
   restore preview, explicit cancel, successful quit, and the exact
   `omarchy-launch-tui` handoff. Include a GitHub remote-present and
   GitHub-remote-missing case, asserting that the TUI reports the distinction
   and that `push` keeps its current implicit-origin behavior. The complete
   `./test/run.sh` suite and the VM restore check remain required before this
   work is considered complete.

The current UI language is English; unless the user requests a full
translation, keep this round in English for consistency with the panel and
CLI, while making the wording user-oriented.

### Restore TUI gate completed — 2026-08-30

- Recoverable no-bundle, listing, preview, target, and apply failures now keep
  the terminal open with retry/Settings/quit actions; explicit `q` remains a
  successful cancel.
- Restore freezes the resolved target, uses a private descriptor-backed
  snapshot, bounds the snapshot to the size measured on the opened inode, and
  keeps the shared artifact path in the journal. Terminal metadata and child
  output are sanitized before display.
- The remaining regular-file/FIFO race between Bash's `-f` check and `open` is
  documented as a residual availability risk of this shell implementation;
  the integrity contract is the already-open regular inode. The real bug found
  in arbitration—copying a growing source past the previewed size—is covered
  by a permanent append regression and fixed with bounded `head -c` copying.
- Restore gate: `./test/run.sh restore.test.sh` — **244 passed, 0 failed**.
  Both fixed Herdr reviewers returned `LIMPO` after the final test-label
  correction; the official arbitration is recorded under
  `.herdr/ask/omabackup-4/`.
- Next slice: finish the friendly shared Config/Restore interaction without
  creating a second destination id or changing push's implicit-origin behavior.

### GitHub/origin visibility gate completed — 2026-08-30

- The old push behavior is preserved: `cmd_push` still derives GitHub from the
  repository's implicit `origin`, keeps it out of `destinations.json`, includes
  it in the default push set, and skips it when a named destination is chosen.
- `config show --json`, `status --json`, the human config view, and the ANSI
  Settings view now expose the effective origin push URL, distinguish a missing
  remote, and keep `configured`/`active` independent from timer availability.
  A common-repository `.git` directory remains the explicit contract; linked
  worktrees remain outside this slice.
- Remote credentials are redacted from displayed URLs, failed `git push`
  details, newly persisted destination errors, and legacy state projected into
  status JSON. Multiple Git `pushurl` values retain the stable scalar contract:
  the first target is shown and the UI says that Git may use more.
- Permanent regressions cover push URL versus fetch URL, exact credential
  redaction, failed-push stderr/state leakage, legacy state, multi-pushurl
  setup, default versus named destination selection, missing origin, and
  configured origin with unavailable timers.
- Focused gates: `./test/run.sh config.test.sh` — **83 passed, 0 failed**;
  `./test/run.sh destinations.test.sh` — **61 passed, 0 failed**. Both fixed
  Herdr reviewers returned `LIMPO` after the final correction round; the
  review warning was explicitly re-sent and both reread `.herdr/reviewer.md`.
- The follow-up interaction work is recorded as completed below.

### Friendly Config/Restore interaction gate completed — 2026-08-30

- Config and Restore now share a terminal-owned ANSI interaction model with
  status-first wording, explicit `Not configured`/unreachable states,
  recoverable invalid input, `q` cancellation, and no-bundle retry/Settings/
  quit actions. Restore keeps preview and apply failures visible instead of
  allowing the terminal launcher to flash and disappear.
- Folder destinations are shown and removed by ordinal, with readable paths
  and “keep the N newest backups” retention wording. Internal ids are
  generated automatically, and the reserved implicit GitHub origin cannot be
  entered as a duplicate destination.
- Schedule editing is guided by minutes, hours, days, and weeks, derives the
  current value as the default, and keeps custom cron as an advanced path.
  Supported cron forms round-trip through the systemd timers; every-minute and
  monthly forms are covered, while lossy conversions are rejected.
- The QuickShell Settings and Restore actions fade the panel before launching
  the same terminal-owned flow. Completion IPC carries the action, exit code,
  and generation token; the wrapper owns the heartbeat, signal status, and
  finite recovery path, so the panel refreshes without getting stuck busy.
  The displayed manifest version is still a clipboard action, not editable
  configuration.
- Human-facing config, destination, schedule, and restore metadata is
  sanitized before terminal rendering; machine-readable JSON and command
  arguments remain unchanged. Permanent tests cover control characters,
  overflow, stale callbacks, signal exits, and launcher failure paths.
- Focused gates: `config.test.sh` — **135 passed, 0 failed**;
  `destinations.test.sh` — **75 passed, 0 failed**;
  `panel.test.sh` — **32 passed, 0 failed**;
  `vm.test.sh` — **23 passed, 0 failed**;
  `restore.test.sh` — **251 passed, 0 failed**. Rounds 8–11 found concrete
  issues; each fix gained a permanent regression that failed before the fix.
  The final corrections cover destination validation, wrapper cleanup/IPC
  bounds and signal forwarding, relative golden canonicalization, calendar
  fallback wording, immediate Escape handling in both TUIs, inherited signal
  dispositions, termios/trap restoration, and the PGID discovery race.
- The fixed reviewers completed the final confirmation in round 12: both
  `omabackup-rev` and `omabackup-rev-2` returned **APPROVE**. The genuine
  signal-semantics disagreement in round 10 was sent to `herdr-ask`; its
  findings were implemented and then re-reviewed by the same fixed pair. The
  operational warning was re-sent in the confirmation request, and both
  reviewers were instructed to reread `AGENTS.md`'s Reviewer colleagues and
  `.herdr/reviewer.md`'s Isolamento section.
- Final verification is complete: `./test/run.sh` — **985 passed, 0 failed**;
  Bash syntax and `git diff --check` are clean. The real VM gate passed again
  on 2026-08-30 using the accepted `golden-final-v2.qcow2` fixture with its
  pinned SSH key: the real artifact restored in the Omarchy guest, the journal
  and file/type/hash checks passed, QuickShell and Hyprland became active with
  an `omarchy-bar` layer, and QMP produced screenshot evidence at
  `/home/brenoperucchi/VMs/omabackup/results/restore-20260830T090504Z.ppm`.
  The runner used the matching `known_hosts` fixture on port 2223 because the
  older `known_hosts-final` belongs to a previous image state; SSH remained
  strict and pinned during the successful run.
- The parent configuration/restore work is **complete**. Settings and Restore
  continue to use one terminal-owned ANSI flow, with no second config format
  and no panel-owned restore path; the QuickShell handoff remains a bounded,
  refreshable launch around that flow.

### Live plugin redeploy — 2026-08-30

- The live symptom had two operational causes, not a missing GitHub code path:
  the installed clone was still at `81409c9`/`0.2.0`, and the new
  `bin/omabackup-tui` existed only as an untracked development file. Git-based
  installation therefore omitted the wrapper that the Panel uses for both
  Settings and Restore. A permanent Panel regression now requires that the
  wrapper is tracked and executable; it failed before publication and passes
  after it.
- Commit `9e5f0ed` bumps the manifest to `0.2.1`, tracks the wrapper, and was
  pushed to `origin/main`. The installed clone was safely fast-forwarded after
  its previous loose changes were preserved in the recoverable stash
  `pre-omabackup-0.2.1 deployment snapshot`, then reloaded successfully:
  `9e5f0ed is live`.
- The machine config had `OMABACKUP_REPO=` even though
  `~/Devs/omarchy-personal` is the configured private dotfiles repository. The
  live CLI was set back to that path through `omabackup config set repo`; the
  resulting status is `tool.version: 0.2.1`, GitHub `configured: true`,
  `active: true`, and `origin -> https://github.com/brenoperucchi/omarchy-personal.git`.
- A live PTY smoke through the installed `bin/omabackup-tui` reached the Restore
  TUI, displayed the actionable `No backups found` recovery screen, accepted
  `q`, and exited cleanly instead of flashing and closing. The panel was
  reloaded after the configuration change. Full suite after the packaging
  regression: **985 passed, 0 failed**.

### Restore/Settings lockup, config naming, and a git-init bootstrap — 2026-08-31

- **The IPC bug the panel redeploy didn't catch.** After the 2026-08-30
  redeploy, the live symptom recurred in a different shape: opening Restore or
  Settings from the panel worked, but returning to the panel afterward left
  both buttons disabled with no way back in short of the 900s recovery timer.
  Root cause: `bin/omabackup-tui`'s `_notify()`/`_heartbeat()` sent completion
  IPC as `omarchy-shell shell call brenoperucchi.omabackup tuiFinished ...` —
  an indirection that does not exist. `omarchy-shell --help` documents the
  real contract as `omarchy-shell <target> <method> [args...]`; the `shell
  call ...` form always returns the literal string `unknown` and never
  reaches `Panel.qml`'s `IpcHandler`, confirmed live against the running
  panel. `externalBusy` therefore never cleared. Fixed by sending the direct
  form for both `_notify` and `_heartbeat`. The existing regressions used
  `assert_contains`, which still passed on the broken, longer string; both
  were tightened to `assert_eq`, and a real heartbeat-argv regression was
  added (the old one's fake `sleep` never returned, so that line was never
  reached by any test).
- **A second, independent, pre-existing bug found by writing a regression for
  the first one.** `lib/tui.sh`'s `tui_read_line()` had its own local
  accumulator named `value`. `cmd_config_tui`'s "Backup repository" and
  "Automatic backups" prompts both called `tui_read_line value` — the exact
  name — so bash's local-shadowing silently swallowed the answer: the
  caller's `value` stayed unset, and the first `set -u` read of it crashed
  with `value: unbound variable`. Neither prompt had ever been exercised
  interactively by a test before now. Fixed by renaming the internal
  accumulator, then hardening `tui_read_line` to explicitly refuse any
  destination name colliding with its own current locals (`case ... return
  1`, the same "make bash itself refuse to run" discipline `_verify_extracted`
  already uses) — review confirmed a bare rename only narrows the collision
  class, it doesn't close it. New `test/tui.test.sh` covers the primitive
  directly.
- **Config menu naming.** `Repository` was confusing because it implied only
  a git checkout would do, and separately shared no visible relationship with
  `Backup folders` (the plain, non-git `dir` destinations used for Restore) —
  two different concepts, similarly named. Renamed to `Backup repository`;
  `Backup folders — add/remove a folder` (options 2/3) stayed plural, matching
  the status header and `config show`, after a review round flagged that a
  singular/plural split put two labels for the same collection on one screen.
- **git-init bootstrap, and three rounds of hardening it.** The user asked
  whether `OMABACKUP_REPO` could work without `.git`. Investigation and an
  `herdr-ask` design round (`omabackup-8`) confirmed git stays required —
  `sync`'s commit, `bundle_cache_path`'s content addressing, `bundle_name`'s
  determinism, the secrets scanner's history half, and `dest_has_github` all
  depend on it — but landed on both reviewers independently recommending the
  same low-risk alternative: offer to `git init` a chosen folder that isn't a
  repo yet, instead of just failing. Implemented in `cmd_config_tui`'s
  "Backup repository" prompt, then hardened over three review rounds
  (`omabackup-15/16/17`, the last one user-authorized past the normal 2-round
  cap):
  - The initial guard (`! -d "$path/.git"`) was wrong in both directions: a
    linked worktree or bare repo has no `.git` *directory* (file, or absent
    entirely), so the offer fired and `git init` just reinitialized the
    existing repo, printing a false "Initialized..." beside the real
    rejection; and a subdirectory of an existing repo has no `.git` of its
    own either, so `git init` could nest a second repo that `config set repo`
    then silently accepted. Fixed with `git rev-parse --git-dir`, which
    resolves upward the way git itself does.
  - `rev-parse --git-dir` only checks ancestors, not descendants, so it said
    nothing about a broad, unrelated, non-empty directory that merely isn't
    inside any repo — reproduced live against `$HOME` itself. Fixed by also
    requiring the target be empty, closing the class without guessing at a
    blocklist of dangerous paths.
  - The trackedOnly-coverage warning that fires after a successful init
    originally named only the live path ("`~/.local/bin` ... commit something
    there") — not actionable, since `collect_tracked_only` reads `git
    ls-files` under `trackedRepoPath` **inside the backup repo**, which the
    live path usually isn't a git repository of at all. Fixed to name both.
    Also added the `select(.enabled != false)` filter every other per-group
    query in this codebase already has.
  - The empty-directory check itself had two more holes, both reproduced live
    and found independently by both reviewers in round 3: `find`'s default
    `-P` policy doesn't follow a symlink given as its own starting argument,
    so a writable symlink to a non-empty tree read as empty while `-d`,
    `git -C`, and `git init` all followed it; and `find`'s stderr was
    discarded with only stdout checked, so a directory `find` could not even
    read (permission denied, or `find` missing from `PATH`) also read as
    "empty" instead of "unknown". Fixed by canonicalizing the target once
    with `realpath -e` and reusing that same resolved path for every check
    and for `git init` itself, and by checking `find`'s exit status alongside
    its output. A third finding (the prompt blocks on input indefinitely,
    with nothing re-checked immediately before the actual `git init`) was
    closed by extracting the three-part check into
    `_config_repo_init_eligible` and calling it again right before the
    mutating step.
  - Full suite after all of the above: **1033 passed, 0 failed**.

### Small follow-up: Restore button color, a coverage gap, manifest 0.2.2 — 2026-08-31

- The footer's Restore button was hardcoded to `Color.muted` regardless of
  state, a leftover from a pre-Button-component `color: cond ? Color.muted :
  Color.muted` no-op that predates this repo's history and was never actually
  distinguishing enabled from disabled by color -- unlike Settings right next
  to it, which already switched to `Color.accent` when enabled. A fully
  enabled Restore read as permanently faded. Fixed to match Settings' own
  pattern; new source-string regression scoped to just `restoreButton`'s
  block (a looser, file-wide check would have passed even on the old code,
  since `settingsButton` already had the correct string elsewhere).
- Auditing test coverage per config-menu option surfaced one real gap: option
  5 ("Send schedule") shares its entire code path with option 4 (`4|5) ...
  choice==4 ? sync : push ...` in `cmd_config_tui`), but only option 4 had
  ever been driven interactively -- option 5's own branch (`push-schedule`,
  "Send schedule saved.", `omabackup-push.timer`) was only ever reached
  through the non-interactive `config set push-schedule` CLI form. Same
  asymmetric-coverage shape as the `tui_read_line` and git-init bugs above.
  New interactive regression closes it, in its own fixture rather than the
  shared `$CH` used by nearby specs (driving option 5 there would have
  overwritten `omabackup-push.timer` out from under a later spec that depends
  on its value).
- Manifest bumped `0.2.1` -> `0.2.2`. This batch (cosmetic fix + test-only
  changes + version bump) was committed and pushed without a blind review
  round first, given its apparent low risk. The user asked for one
  afterward anyway (`omabackup-18`, reviewing the pushed commit directly)
  and it was worth it:
  - Both reviewers independently converged on the same finding
    `omabackup-rev-2` had already raised for `omabackup-17`:
    `_cfg_tui_home` feeds the TUI a fixed keystroke script over a PTY via
    `script -qec` with no timeout. A keystroke count that falls out of phase
    with what the TUI actually shows hangs indefinitely instead of failing
    -- measured live at 3h34 stuck, freed only by `kill -9` on the wedged
    child. Fixed by wrapping it in `timeout --foreground --kill-after=5s
    15s`, the same pattern `test/vm.test.sh`'s own runner already uses.
  - The new Restore-button regression's `awk` block-extraction matched the
    closing brace at one literal indentation depth; a reindent would have
    made it run to EOF and silently pull `settingsButton` in too (which
    already had the string being checked for), passing even with
    `restoreButton` regressed back to broken. Fixed to match at any
    indentation.
  - The new "Send schedule (5)" regression was named "not just sync" but
    never asserted sync stayed untouched -- a regression that wrote to
    both timers would have passed. Added the missing assertion, and
    trimmed a stray blank keystroke that was being silently absorbed by
    the main menu as an invalid choice.
  - Fixed in a follow-up commit, not an amend.
- Full suite: **1036 passed, 0 failed** before the `omabackup-18` follow-up,
  **1037 passed, 0 failed** after it.

### Bar icon iteration, a GitHub button, and a timeout fix that didn't (`omabackup-19`) — 2026-09-01

- The bar icon changed several times live, at the user's direction, comparing
  each candidate against the actual installed font: `fa-save` (generic) ->
  `fa-layer-group` (rendered as a blank box -- the installed JetBrainsMono
  Nerd Font only carries the classic Font Awesome block, confirmed via
  fontTools) -> `fa-code-branch` -> Material Design's `md-sync` /
  `md-sync_circle` / `md-database_sync` / `md-folder_sync` -> back to
  `md-sync`, the final choice. `dimmed: root.covered` (a fixed 0.45 opacity
  from the shared `WidgetButton`) was replaced with a direct
  `opacity: root.covered ? 0.75 : 1.0` -- confirmed live as nearly invisible
  against the user's transparent bar. `fontSize` went from `Style.font.caption`
  (10px, in a 21px slot) to a literal 16, later corrected to `Style.font.heading`
  (see below).
- The `github` destination (implicit via `OMABACKUP_REPO`'s `origin`, DESIGN.md
  §3) moved from a non-clickable chip in the Destinations list to its own
  button in the top action row, right-justified next to "Back up
  now"/"Check again". Clicking it opens the **local** repository in the file
  manager (`Util.execArgv(["xdg-open", root.config.repo])`, the shared
  injection-safe launcher first-party plugins already use) -- deliberately
  not github.com, since that would start a network trip from a read-only
  status button with no confirmation. The Destinations section below is now
  only about `dir` destinations (`root.otherDestinations`) and hides once
  none exist.
- Also: Hyprland's `decoration:rounding` was changed from 12 to 0 in
  `~/.config/hypr/looknfeel.lua`, at the user's request, to make every panel
  square -- this is a system-wide setting read live by the shared
  `Style.cornerRadius` token, not something a single plugin can override
  (`KeyboardPanel`'s own `BorderSurface` hardcodes `radius: Style.cornerRadius`
  with no exposed override property). Confirmed both Time Machine and OmaVault
  read the identical token; OmaVault's square-looking demo gif reflects its
  author's own (low/zero) rounding setting, not anything the plugin did
  differently.
- Review round `omabackup-19` (15-commit batch since `omabackup-18`) found one
  real regression the two rounds before it had both praised as fixed:
  `_cfg_tui_home`'s `timeout --foreground` (`fee0888`) does not actually bound
  anything. `--foreground` stops `timeout` from creating its own process
  group, so it can only signal its direct child (the wrapping `bash -c`) --
  `script` and the TUI inside it are grandchildren, survive as orphans still
  holding the pipe open, and the command substitution hangs exactly as
  before. `omabackup-rev-2` reproduced this live (stuck >2 minutes with the
  "fixed" code) and proved dropping `--foreground` closes it (rc=124 at
  ~17s). Fixed for real this time, plus a permanent regression that pins the
  actual elapsed time, not just the marker text, since asserting the text
  alone is exactly what let the broken version look fixed for two review
  rounds. Also fixed: the GitHub button's status (error / last-sent age) had
  moved from always-visible chip text to a tooltip that `qs.Ui.Button` only
  shows on mouse hover, never on keyboard focus -- restored as visible text
  alongside the tooltip, not instead of it.
- **Known gap, not fixed this round:** the 35-assertion `panel.test.sh` gate
  never actually instantiates `Panel.qml` itself -- `_qml_probe` only loads
  standalone probe files, and `Panel.qml` is otherwise just grepped as a
  string. A broken `Util.execArgv` call, a `dir` destination lost or
  duplicated by the `otherDestinations`/`githubDestination` split, or a
  straight syntax error in any of this round's new lines could in principle
  pass 35 green checks undetected. Live reloads on the real installed plugin
  and the user's own screenshots are the only evidence any of this actually
  works today. Building a harness that instantiates the real `Panel.qml`
  with synthetic `dir`/`github` destinations and intercepts the click argv is
  real, separate work -- flagged, not attempted here.
- Full suite: **1039 passed, 0 failed**.

### Settings TUI: closing the "dead end" gaps in options 1/4/5/6 — 2026-09-01

The user reported setting "Backup repository" to a directory that did not
exist yet and hitting a raw `repo must point at an existing git repository`
with no way forward from inside the TUI. That widened into an explicit
request: audit both the Settings and Restore TUIs for every point where the
flow just fails instead of offering a path to success, before fixing broadly.

The audit found Restore already at the target standard --
`_restore_tui_recovery` wraps every failure in "Try again / Open backup
settings / Cancel", so nothing there needed to change. The Settings TUI's
main loop was equally robust at the mechanical level (never crashes, always
returns to the menu), but three concrete points repeated a non-interactive
CLI's raw `die` text and stopped, with no menu path to the fix:

- **Options 4/5/6 (Backup schedule, Send schedule, Automatic backups)** all
  die the same way on a repo-configured machine that never ran `omabackup
  install`: `"timers are not installed yet -- run: omabackup install"` --
  and there was no "install" option anywhere in the 1-6 menu, so a new user
  working through the obvious order (1 -> 4/5/6) hit a wall only a shell
  could clear. Fixed with `_config_tui_offer_install` (lib/config.sh): on
  that specific message, offer to run `omabackup install` right there and
  retry the original schedule/enabled change. Viable because `cmd_install`
  only needs `OMABACKUP_REPO`, already on disk by the time option 1 has run
  (bin/omabackup loads `~/.config/omabackup/env` at startup; an
  already-set variable always wins over it).
- **Option 1, a repository path that does not exist at all** -- the
  originating report. The existing git-init offer only fired for a directory
  that already exists; a path with nothing at it fell straight through.
  None of the existing-directory hazards (already a repo, nested repo,
  `$HOME`-sized directory) apply to a path with nothing there yet, so the new
  branch only has to guard `mkdir -p` itself failing. The trackedOnly-groups
  coverage note that used to live inline in the git-init branch was pulled
  out into `_config_repo_tracked_only_note` so both branches share it instead
  of duplicating ~25 lines of jq.
- **Option 1, after either successful `git init`** -- the second half of the
  originating request: offer to also create a private GitHub repository via
  `gh repo create --private --source=<path> --remote=origin` (no `--push`;
  the repo is empty right after init anyway, and the next sync/push cycle
  sends real content). Gated on `gh` being installed and authenticated,
  checked with `gh auth token` -- a local credential-store read, not a
  network round trip, matching this file's existing "never probe the network
  just to decide whether to show a prompt" posture. Silent (no prompt at all)
  when gh is missing or unauthenticated: unlike the install offer, there is
  no dead end to rescue here, just a convenience on top of an already-usable
  local repository. `$GH` (`bin/omabackup`, next to `$SYSTEMCTL`) is
  overridable via `OMABACKUP_GH`, the same stub-injection pattern the
  systemd-timer tests already use.
- 28 new regressions in `test/config.test.sh`, each confirmed to fail against
  the pre-fix code (`git stash` the two source files, rerun, restore) before
  being counted as done: accept/decline/fail for the install offer (both
  schedule and enabled), accept/decline/fail/unavailable/unauthenticated for
  the GitHub offer (both the existing-directory and newly-created-directory
  branches), and accept/decline/mkdir-failure for the create-directory offer
  itself. `_cfg_tui_home` gained a 4th optional argument for a `gh` stub path
  and defaults `OMABACKUP_GH` to a path nothing creates, so every git-init
  keystroke script written before the GitHub offer existed keeps working
  unchanged -- the same "keystroke count falls out of phase" failure mode
  `_cfg_tui_home`'s own timeout bug (above) was about, avoided here by
  keeping the new prompt opt-in per test rather than always-on.
- Full suite: **1085 passed, 0 failed**.

#### Review round `omabackup-20`: a nested-repo hole, a lost-write race, and a non-standard `gh` invocation

Both reviewers found real, independent problems in the round above, converging
from different angles on the same underlying ordering defect:

- **`omabackup-rev`, CONFIRMADO** -- the "doesn't exist yet" branch's `[[ ! -e
  ]]` check says nothing about the path's ANCESTORS. A target like
  `~/existing-repo/new-subdir` (the leaf absent, the parent already a git
  repository) passed straight through, and accepting the offer would nest a
  second repository inside the first -- exactly the hazard rounds 15-17 closed
  for a target that already exists, unguarded here for one that does not yet.
  Fixed with `_config_repo_create_eligible` (lib/config.sh): walks up from the
  target to the nearest EXISTING ancestor (there is always at least one, `/`)
  and asks `git rev-parse --git-dir` about that instead, since git itself
  cannot be asked about a path that is not there. Also closes the race
  `omabackup-rev` flagged in the same finding -- `mkdir -p` treats an
  already-existing directory as success rather than failure, so a second
  `_config_repo_init_eligible` gate now runs on what `mkdir -p` actually
  produced, right before `git init`, instead of trusting the pre-mkdir check.
- **CONFIRMADO from both reviewers, independently** -- `git init` succeeded,
  then the flow blocked on the optional GitHub offer (a prompt, then a real
  `gh` shell-out), and only after that returned did `config set repo` persist
  OMABACKUP_REPO. An interruption during either step left a valid, freshly
  initialized local repository -- and possibly a real private GitHub
  repository with origin already wired -- with OMABACKUP_REPO never saved, and
  no way back in: a second attempt at the same path no longer offers to init
  it, since it is already a repository by then. Fixed by moving `config set
  repo` to run immediately after `git init` succeeds, before the GitHub offer
  -- the offer is now strictly additive on top of an already-consistent,
  already-persisted state. Proven with a new regression that has the `gh`
  stub check, at the exact moment its own `auth token` availability call
  runs (before its prompt is even shown), whether OMABACKUP_REPO is already
  on disk.
- **`omabackup-rev-2`, well-evidenced, treated as valid** -- `gh repo create
  --private --source=<path> --remote=origin` omitted the repository name.
  `gh repo create --help` (gh 2.98.0, this machine) documents the
  non-interactive form as requiring name + one of `--public/--private
  /--internal`; without it, in the exact window identified above, the door
  was open for `gh` to read from the same stdin the TUI itself was using.
  Confirmed non-interactive on the failure path only (deliberately not
  probed on the success path, to avoid creating a real repository just to
  check). Fixed by passing `"$(basename -- "$path")"` as the name --
  literally gh's own documented example.
- **Fixed, not from a specific numbered finding but the same root cause** --
  `_config_tui_offer_install`/`_config_tui_offer_github` printed their
  underlying command's output directly, but `cmd_config_tui`'s loop clears
  the whole screen (`tui_header`'s `ESC[2J`) before the next prompt draws, so
  on failure that diagnostic was gone before a real user could read it --
  and, specifically for install, the `notice` that survived the redraw was
  the ORIGINAL "timers are not installed yet -- run: omabackup install",
  telling the user to run the exact command that had just failed, with less
  information than before the offer existed. Both helpers now set a
  `CONFIG_TUI_INSTALL_OUTPUT`/`CONFIG_TUI_GITHUB_OUTPUT` global (the same
  convention `CONFIG_TUI_SCHEDULE` already uses) instead of printing, and
  both call sites fold it into a durable `notice`/prefix on both success and
  failure.
- Also fixed, cheap and low-risk: the two `_config_tui_offer_github` call
  sites now honor its documented `rc==3` ("terminal went away") the same way
  its install sibling already does, instead of silently falling through as
  if declined; and `_config_repo_tracked_only_note` now `return 0`s
  explicitly instead of relying on its last conditional's own exit status,
  which happened to be 1 whenever there was nothing to report -- harmless
  today (no `set -e`, no caller checks `$?`), flagged as a latent trap for
  whenever either changes.
- 5 new regressions (2 for the nested-repo/ordering fixes above, 3 covering
  the argv and notice-content changes the other fixes needed); the existing
  batch's `gh repo create` argv assertions and the two "installed and
  scheduled" assertions were updated to match the corrected invocation and
  the now-durable success notice.
- Full suite: **1090 passed, 0 failed**.

#### Review round `omabackup-21` (correction round 2 of 2): a real argv bug, and two testing-rigor gaps

`omabackup-rev-2` re-verified every round-20 fix independently (ran
`_config_repo_create_eligible` by hand against 8 constructed paths, traced
the reordering through every branch it could have broken) and approved with
no new findings. `omabackup-rev` found three real gaps in round 20's own
fixes:

- **P2, a real bug** -- the just-fixed `gh repo create` call still put the
  repository name FIRST, unterminated: `gh repo create <name> --private
  --source=... --remote=origin`. A directory whose basename starts with `-`
  (reproduced live with one literally named `--help`) is then read by `gh`
  as an OPTION instead of the positional name -- `gh repo create --help
  --private --source=... --remote=origin` just prints `gh`'s own help and
  exits 0 without creating or validating anything, and the helper reported
  that exit code as success. Fixed by moving every flag before the name and
  terminating option parsing with `--`, the same pattern this file already
  uses everywhere else a value could start with `-` (`git init -q --
  "$path"`, `rm -f -- "$tmp"`). New regression drives this through a real
  directory named `--help` and asserts the resulting argv.
- **P3, testing rigor** -- the round-20 regressions proving diagnostic output
  survives to the user (the install/GitHub failure notices) only checked
  substring presence anywhere in `_cfg_tui_home`'s raw PTY transcript. The
  PRE-fix code also printed that same text, transiently, right before the
  next `tui_header` cleared it -- so those assertions would have passed
  identically against the broken version; they proved nothing about
  survival past the clear. Fixed by adding `_cfg_tui_last_frame` (bash's own
  greedy `##` prefix removal against the literal `ESC[2J` byte sequence,
  isolating everything printed after the LAST clear) and pointing the two
  affected assertions at it instead of the raw transcript.
- **P3, testing rigor** -- the round-20 nested-repo regression only covered
  `_config_repo_create_eligible`'s ancestor check, not the second half of
  that same fix: the `_config_repo_init_eligible` gate that runs on what
  `mkdir -p` actually produced, right before `git init`, closing the race
  where `mkdir -p` treats an already-existing (and possibly since-populated)
  directory as success rather than failure. New regression shadows `mkdir`
  itself on `PATH` (it has no override variable of its own, unlike
  systemctl/gh) via a 5th argument added to `_cfg_tui_home`, with a stub
  that behaves exactly like the real `mkdir -p -- <path>` except for one
  specific race-marker target, where it also drops a file into the
  directory before returning success -- proving the second gate actually
  fires, not just that the underlying primitive works in isolation.
- 4 new regressions; both reviewers agreed this is the natural stopping
  point (`omabackup-rev-2`: "Não vejo nada que justifique uma terceira"),
  matching the review protocol's 2-correction-round budget.
- Full suite: **1096 passed, 0 failed**.

### Persistent log of what OmaBackup does — 2026-09-01

Motivated by a real screenshot: the panel showed `config: terminal command
exited with status 130` with no way to find out what actually happened.
`Panel.qml`'s `root.lastError` is a plain QML property, never written to
disk. Separately confirmed live that `sync`/`push`'s systemd-timer runs
already have a real log (`journalctl --user -u omabackup-sync.service -u
omabackup-push.service`) — the gap is everything else: an interactive
Config/Restore TUI session, and any command run by hand.

**Design consultation before any code (`herdr-ask` round `omabackup-10`)**,
per the user's explicit request to review the plan with the reviewer pair
first. Both reviewers found real problems with the first draft, two severe
enough that it would not have worked correctly in production:

- `die()` (`bin/omabackup:98`) calls `exit 1` directly, so a post-call
  wrapper ("run the function, then log after it returns") never runs for
  anything that fails via `die` -- most real failures in this codebase.
  Fixed with an `EXIT` trap installed before dispatch, not a wrapper.
- `Panel.qml`'s `resolveProc` (confirmed live) prefers PATH over the plugin
  directory for the CLI path the panel hands to `bin/omabackup-tui`. The
  original draft derived `OMABACKUP_ROOT` as `dirname(dirname($cli))` --
  silently wrong on a machine where `omabackup` is actually on PATH, a
  failure invisible to every test (which always invokes this repo's own
  binary directly). Fixed by having `bin/omabackup-tui` call a new internal
  `omabackup log-event ACTION OUTCOME [DETAIL]` subcommand on the exact
  `$cli` path it just ran, instead of sourcing `lib/log.sh` and deriving a
  root itself.

Also from that consultation: pruning by `find -mtime` was replaced with
per-day files (`omabackup-YYYY-MM-DD.log`, no rename step) and a filename-
date string comparison against a cutoff -- exact "N calendar days," not
`-mtime`'s "+N*24h with truncation" (confirmed live: `-mtime +30` keeps 31
days); a persistently-failing `verify`/`status` (the panel polls every
`refreshIntervalSec`, confirmed live as 900s default/60s floor, not "a few
seconds" as first assumed) now coalesces into one transition line plus one
daily heartbeat, not one line per poll; `restore` without `--apply` that
refuses is now logged (the original scope table said "never," silently
dropping the single most useful line this tool produces); and
`OMABACKUP_LOG_SKIP=1` on both systemd units keeps the file log from
duplicating the journal.

New: `lib/log.sh` (`_log_write`/`_log_run_always`/`_log_run_on_failure`,
config/state split mirroring `lib/destinations.sh`'s own stated principle
-- `log.json` for the user's retention-days intent, `$OMABACKUP_STATE/log/`
for the events themselves). `omabackup config set log-retention-days N`,
`config show`'s new `Log retention: N days` line, and Settings TUI option
7 round out the surface.

**Two implementation bugs found and fixed against the project's own test
suite, not by review:**

- The full suite regressed from comfortably-under-600s to exceeding it
  after wiring in `_log_write` -- traced to running the flock+prune scan on
  every single write. Fixed by gating it on this being the first write to
  actually create today's file (pruning only ever removes files older than
  today, so repeating it same-day was pure waste).
- `test/panel.test.sh`'s own signal-testing stub CLIs (infinite-loop
  processes simulating a supervised CLI in isolation) do not implement
  `log-event` -- the wrapper's new post-exit call launched a second copy of
  the infinite loop, hanging the suite. Fixed by giving each affected stub
  an early `[[ "$1" == log-event ]] && exit 0`, and bounding the wrapper's
  own call with `timeout --kill-after=2s 5s` regardless (defense in depth:
  `$cli` is trusted in production, but nothing here should be able to make
  the panel wait forever if it somehow is not). Two further stubs
  (`HANDOFF_CLI`, `TTY_CLI`) got the same guard for a quieter corruption
  case -- the wrapper's own log-event call re-invoking them would have
  overwritten a file their *real* invocation's assertion depends on.
- `test/log.test.sh`'s own new Ctrl-C regression needed the same fix
  `test/panel.test.sh`'s already-proven one uses and the new draft had
  missed: `kill -INT <wrapper-pid>` is silently swallowed (bash sets
  SIGINT to `SIG_IGN` for an async job, inherited down through `script` to
  the wrapper, and a `trap` cannot override a `SIG_IGN` inherited at a
  bash process's own startup) -- the fix is `env --default-signal=INT,QUIT`
  immediately before the wrapper inside the `script -qec` string, plus
  writing the literal `\003` byte into the pty rather than signaling the
  PID directly, exactly mirroring `test/panel.test.sh`'s own working
  pattern instead of reinventing a second way to deliver the same signal.
- 41 new regressions in `test/log.test.sh`, each confirmed against the
  pre-fix code (`git stash -u` the implementation, keeping the new test
  file present, rerun, restore) before being counted as passing --
  including a `die()`-triggered failure, exact-boundary pruning, and the
  actual motivating case: `bin/omabackup-tui` driven through a real PTY
  with the real CLI, Ctrl-C delivered, confirming `signal=INT` lands in the
  log.
- Full suite: **1132 passed, 0 failed**.

#### Review round `omabackup-22`: a false "ok" on signal, real state pollution, and five more

`herdr-review` on the implementation (not the design, already consulted
separately) found ten real problems, seven from `omabackup-rev` and three
from `omabackup-rev-2` -- the most severe of which was live-reproduced on
this machine, not just in a test:

- **CONFIRMADO, most severe** -- the dispatch's `EXIT` trap caught `die()`
  correctly but had no signal traps of its own. A real Ctrl-C (or `kill
  -INT`) on a manually-run command reached the `EXIT` trap with whatever
  `$?` was set to BEFORE the signal -- reproduced live: bash reports `0`
  there, so an interrupted `sync` logged a false **`ok`**, the exact class
  of error this project treats as the worst a backup tool can make.
  `omabackup-rev` found the same gap from the die()-ordering angle (a
  `--groups`-parse-time die() happened before the trap existed at all, and
  an unrecognized command fell through with no policy). Fixed together:
  the trap installs immediately after `CMD` is captured (before argument
  parsing, which can also die()), `LOG_POLICY` starts at `failure` as a
  safe default and is only refined once `CMD`/`ARGS` are fully known, and
  new `HUP`/`INT`/`TERM` traps mirror `bin/omabackup-tui`'s own
  (129/130/143), so the human-run and panel-launched paths agree on what a
  signal means. Verified safe against the existing interactive-TUI signal
  handling: `lib/tui.sh`'s `tui_read_line` saves/restores traps via `trap
  -p` generically, so it does not matter what was there before.
- **`omabackup-rev`, real and currently active** -- `log-event` itself
  required the group manifest to exist, so exactly the failure it exists
  to report (a broken/missing manifest during an interactive session) also
  killed the notification. Fixed by exempting `log-event` from the
  manifest checks.
- **`omabackup-rev`, real and currently active on this machine** --
  `test/panel.test.sh`'s own `status --json` version probe had no
  `HOME`/state isolation, so every suite run wrote a real baseline/
  coalescing entry into this machine's actual
  `~/.local/state/omabackup/log/` -- confirmed by inspecting it directly.
  Fixed with an isolated `HOME` plus an explicit `OMABACKUP_LOG_SKIP=1`
  (this probe is about status's JSON, not logging).
- **`omabackup-rev`** -- `flock -x` with no timeout could hang the `EXIT`
  trap indefinitely if another logger was suspended holding the prune
  lock, after the wrapped command had already finished. Fixed with `-w 5`;
  a timed-out lock skips pruning rather than blocking exit. The coalescing
  state (`.last-*`) read/decide/write/update sequence had the same gap at
  a different layer (two concurrent first observations could both write a
  baseline) -- fixed with a per-action lock, same bound.
- **`omabackup-rev`** -- `log.json`'s `retentionDays` was only checked
  `>= 1`, so a hand-edited file with an absurd value (or one `jq` prints in
  exponential notation) passed as valid and reached the cutoff-date
  arithmetic unbounded; `config validate` did not look at `log.json` at
  all. Both fixed.
- **`omabackup-rev`** -- `OMABACKUP_LOG_SKIP=1` only reached the systemd
  *templates*; `cmd_install` is the only thing that ever writes the live
  units, and `reload` (the documented update path, and what `omarchy
  plugin update` calls) never touched them -- confirmed live: this
  machine's own installed `.service` files still lack the line. Fixed with
  a narrow refresh inside `reload` that rewrites only the two `.service`
  files (never `.timer`, which would discard a configured schedule) when
  a units directory already exists.
- **`omabackup-rev-2`, P3** -- two of the seven wrapper-invoked stubs in
  `test/panel.test.sh` (`HEARTBEAT_HOME/cli`, `HBARGV_CLI`) were safe
  against the new `log-event` call only by accident of timing, unlike the
  other five, which had an explicit guard. Given the explicit guard too,
  for the same reason.
- **`omabackup-rev-2`, P3, documented not fixed** -- pruning only runs on
  a write, and both systemd units now skip writing entirely, so "keep N
  days" on a mostly-idle machine is closer to "keep N days of write
  activity." Impact is small (nothing writes, nothing grows) and rev-2
  did not push past documenting it; noted in `lib/log.sh`'s own comment.
- Everything else `omabackup-rev-2` checked (log-event's `timeout`
  bounding, coalescing/heartbeat correctness including exactly-once-per-
  day firing, the append/prune race, both of this round's own earlier
  self-found-and-fixed bugs) came back clean, verified independently
  against a sandbox rather than just re-reading the code.
- 15 new regressions in `test/log.test.sh` (51 total), covering: a die()
  during argument parsing before the old trap-install point, `log-event`
  with no manifest present, a real `SIGINT` mid-`sync` (via `env
  --default-signal=INT,QUIT`, the same disposition-reset bin/omabackup-tui
  already needed -- a plain `kill -INT` on a backgrounded test process is
  silently swallowed for the identical POSIX reason) asserting no false
  `ok`, bare `config` now being logged at all, an over-limit `log.json`
  correctly falling back to the default, `config validate` reporting it,
  eight concurrent processes racing the same first observation producing
  exactly one line, and `reload` refreshing an already-installed
  `.service` file while leaving a configured `.timer` schedule untouched.
- Full suite: **1147 passed, 0 failed**.

#### Review round `omabackup-23` (correction round 2 of 2): a real unit-truncation risk, and a regression from round 22's own fix

`herdr-review` on round-22's fixes found four more real problems (all from
`omabackup-rev`) and one regression `omabackup-rev-2` traced to round 22's
own change (their P2 from round 22 -- the signal traps -- verified correct
by independent reconstruction, not by re-reading the tests):

- **CONFIRMADO-shaped, most severe** -- `omabackup-rev`'s P1: `cmd_reload`'s
  new service-file refresh (round 22) used a plain `>` redirect, which
  truncates the target FIRST -- a read/write failure partway (disk full
  included) left the live unit empty or partial while `|| true` silently
  swallowed it, and `reload` still reported success. Fixed with a temp
  file in the same directory, a non-empty-output check, and an atomic
  `mv` only on success; a failure now leaves the previously-working unit
  untouched and prints a warning instead of dying (reload's own real job
  -- verifying the shell restart -- should not block on this).
- **`omabackup-rev`'s P2, converging with `omabackup-rev-2`'s new P3** --
  round 22's dispatch-policy fix only half-closed the gap it meant to:
  `LOG_POLICY` still parked at a single `failure` default until AFTER
  argument parsing, so `sync --groups`'s parse-time die() stayed
  misclassified as `failure` (coalesced against unrelated state, instead
  of always logging the way `sync` is supposed to), `OMABACKUP_LOG_SKIP`
  applied too late to cover a parse-time die on a timer-triggered run, and
  -- the regression `omabackup-rev-2` found live -- `help`/`version`/
  `artifacts`/no-CMD-at-all never got their own `never` case in the
  post-parse refinement, so they fell into the `failure` default and each
  wrote a one-time "ok" baseline, one of them under a literally empty
  action name. Fixed by splitting into two passes: a coarse one, `$CMD`
  alone, immediately after capturing it (before any parsing that can
  die()), applying `OMABACKUP_LOG_SKIP` right there; a second pass after
  ARGS is known only narrows it for config/restore's own sub-command
  distinctions, which `$CMD` alone cannot decide.
- **`omabackup-rev`'s P2** -- the wrapper double-logs a panel-launched
  session: the child's own dispatch policy for bare `config`/`restore`
  writes one entry, and the wrapper's own post-exit `log-event` call
  writes a second for the exact same session. Fixed with a new
  `OMABACKUP_TUI_SUPERVISED=1` the wrapper sets on the CLI child it
  launches; the child's dispatch checks it and skips its own self-log for
  a bare interactive session, leaving the wrapper's call as the sole
  record. Same finding, Restore half: bare `restore` shared its
  coalescing marker with a specific artifact preview call (the outer
  session's own eventual "ok" could silently overwrite an inner preview's
  "failed") -- fixed by giving the bare session its own action name,
  `"restore (interactive)"`, distinct from a plain `"restore"` preview
  call.
- **`omabackup-rev`'s P2** -- deferred, not fixed this round, given the
  2-round correction budget and its narrow/cosmetic shape:
  `cmd_restore_tui` installs its own INT/TERM/HUP traps for snapshot
  cleanup, which override (not chain with) the new dispatch-level ones
  during a Restore session specifically -- `omabackup-rev-2` independently
  confirmed (by reconstructing the exact trap composition, not by reading
  the code) that this causes no interference and no incorrect behavior;
  the only consequence is that a Ctrl-C mid-Restore-session logs
  `"failed (exit 130)"` instead of the more descriptive
  `"failed (signal INT)"` -- the exit code, the EXIT trap firing, and the
  absence of a false "ok" are all still correct. Noted here as a known,
  accepted limitation rather than silently dropped.
- 8 new regressions in `test/log.test.sh` (59 total): bare/`help`/
  `version`/`artifacts` writing nothing at all, a repeated parse-time
  die() on `sync` logging every time instead of coalescing, the
  `OMABACKUP_TUI_SUPERVISED` suppression (and its absence still logging
  normally), the distinct bare-restore action name, and a reload
  service-refresh failure (an unwritable units directory) leaving the
  working unit byte-for-byte untouched.
- This is correction round 2 of the review protocol's 2-round budget for
  this implementation; `omabackup-rev-2` reviewed independently by direct
  reconstruction/reproduction rather than re-trusting the test suite for
  the highest-severity claims (their own explicit method note this round).
- Full suite: **1155 passed, 0 failed**.

#### Review round `omabackup-24` (correction round 3 -- final): a mis-cited "safe", and two items escalated to the user

`herdr-review` on round-23's fixes found four more problems (two from
`omabackup-rev`, two from `omabackup-rev-2`) and, notably, one of them was
`omabackup-rev-2` publicly correcting a claim my own dispatch request had
attributed to them:

- **P3, mis-citation corrected by the reviewer themselves** -- round 23's
  deferral of the `cmd_restore_tui` trap-chaining issue described it in the
  next round's request as something `omabackup-rev-2` had "already
  independently confirmed ... causes no interference/incorrectness."
  `omabackup-rev-2` opened their round-24 verdict by explicitly rejecting
  this: what they verified in round 23 was a *different* code path
  (`tui_read_line`'s save/restore via `trap -p`), never `cmd_restore_tui`
  itself. They then tested it for real and found the deferral's premise
  did not fully hold: `cmd_restore_tui`'s RETURN trap did `trap - RETURN
  INT TERM HUP` -- removing, not restoring, the dispatch-level signal
  traps -- so a signal landing in the narrow window between
  `cmd_restore_tui` returning and the process actually exiting reached the
  EXIT trap untrapped, reopening the exact false-"ok" bug round 23 existed
  to close. Both reviewers converged on the same one-line fix: `trap -
  RETURN` only, leaving INT/TERM/HUP bound (their handlers are already
  idempotent, so a signal in that window still exits 130/143/129 -- just
  without the more descriptive "signal=INT" phrasing a session-scoped
  Ctrl-C gets elsewhere). Fixed. Noted for next time: don't characterize a
  deferred item's safety more strongly than what was actually verified,
  and say so plainly in the next round's request rather than compress it.
- **`omabackup-rev`'s P3** -- `_rewrite_execstart` (called by both
  `cmd_install` and `cmd_reload`'s new refresh) calls `die()` -- a real
  `exit` -- for a source path containing a single quote or an unexpected
  `ExecStart` shape. Running in the main shell, that would have killed
  `reload` outright for a single malformed template: no warning, no temp
  cleanup, and none of `reload`'s own real job (verifying the shell
  restart) for either unit, not just the malformed one. Fixed by wrapping
  the call in an explicit `( ... )` subshell, containing the `exit` to
  just that one unit's generation attempt.
- **`omabackup-rev`'s P2, escalated to `omabackup-scout` (the project's
  arbiter agent) at the user's explicit direction -- decided, not fixed**
  -- `cmd_reload`'s round-23 atomic-write fix is atomic per file but not
  across the pair, nor relative to `daemon-reload`: a failure between the
  two `mv`s (or between both `mv`s and `daemon-reload`) can leave disk and
  loaded-unit state briefly inconsistent. `omabackup-rev` wanted a
  two-phase-commit-style fix (generate and validate both temps before
  moving either, roll back the pair on any later failure).
  `omabackup-rev-2` tested both failure sequences directly and judged the
  current behavior "aceitável": nothing is truncated, the warning prints,
  and a later `reload` retries both units -- a genuine severity
  disagreement between the two reviewers on the same facts. Rather than
  decide alone, this went to `omabackup-scout`, this workspace's read-only
  arbiter for exactly this kind of reviewer disagreement (it re-read both
  verdicts and the current code before ruling): **do not fix now** --
  `omabackup-rev-2`'s severity call stands, since systemd keeps the old
  units loaded when the pair fails, nothing is corrupted, and the next
  `reload` reconciles the pair on its own; two-phase-commit rollback would
  add disproportionate complexity for a transient, recoverable
  inconsistency.
- **`omabackup-rev`'s P2, documented not fixed, escalated to
  `omabackup-scout` for the same reason -- decided, not fixed** --
  `config set --groups`/`restore --apply --groups` parse-time `die()`s
  still land under the coarse `failure` policy instead of `always`, the
  same class of gap `sync --groups` had (fixed in round 23) but not
  extended to these two, since classifying them correctly needs `ARGS`,
  which only exists after the parsing that can itself die(). Lower
  severity than a false "ok" -- reduces visibility on a *repeated* rare
  parse mistake, does not misreport an outcome. Not a reviewer conflict
  (both agreed on the fact and the P2 severity) but still put to
  `omabackup-scout` since it was a scope call made under a budget
  constraint rather than a settled decision: **keep documented, do not fix
  now** -- the first occurrence is still logged correctly; only a rare
  *repeat* of the same invalid `--groups` value coalesces. Fixing it would
  mean re-parsing argv a second time ahead of the real parser, duplicating
  a sensitive classification rule with its own risk of drifting out of
  sync -- worth a dedicated pass with its own regressions and review, not
  a patch appended to an already-over-budget correction cycle.
- Both reviewers independently re-verified everything from round 23 stayed
  correct: the two-pass `_log_policy_for_cmd` split covers every `$CMD`
  value by construction (including an unrecognized command, and the
  now-fixed `help`/`version`/`artifacts`/bare-invocation regression),
  `OMABACKUP_TUI_SUPERVISED` is scoped only to the two bare-interactive
  branches (not `config set`/`restore --apply`, so a supervised session's
  own real mutating actions still log normally), and the atomic
  service-file write pattern itself (temp in the same directory, `-s`
  check, `chmod --reference`, `mv -f` only on success) is correct in
  isolation -- `omabackup-rev-2`'s own independent full-suite run came
  back **1155 passed, 0 failed**, matching this session's own count.
- 3 new regressions in `test/log.test.sh` (67 total): the RETURN trap
  extracted directly out of `bin/omabackup` (not a frozen copy) and
  replayed to confirm INT stays bound afterward -- the highest-priority
  of the three, since it is the actual false-"ok"-reopening fix; a
  malformed source unit's `_rewrite_execstart` failure proven contained to
  that one unit (the other unit still refreshes, and `reload` still
  reports success) rather than aborting `reload` outright; and Settings
  opened from Restore's own recovery menu proven to get its own log
  record instead of silently inheriting the outer session's
  `OMABACKUP_TUI_SUPERVISED` suppression.
- This is correction round 3, past the review protocol's 2-round budget;
  both reviewers explicitly agreed this should be the last automatic
  round ("Concordo que esta seja a última rodada automática" --
  `omabackup-rev-2`). The two items above that were not fixed this round
  are reported to the user rather than resolved unilaterally or taken to
  a fourth round.
- Full suite: **1163 passed, 0 failed**.

## Two more marketplace security findings: an unbounded restore extraction, and Panel.qml process/output containment

Follow-up on issue #3968 after the AGENTS.md fix (`cd4857e`): `HANCORE-linux`
flagged two more blockers at HEAD `cd4857e`, unrelated to logging.

**1. `lib/bundle.sh:482` (`_zstd_extract`) -- restore decompressed an
artifact fully before verification, with no size limit at all.** A shared
destination is not a trusted source, and `verify_bundle`/`cmd_restore` both
extract BEFORE checking anything -- extraction has to happen to have
something to check. zstd's ratio is not bounded by the compressed file's
size on disk (a 1.6KB archive of 50MB of zeros, built and measured live,
decompresses to the full 50MB), so a hostile or corrupted artifact could
fill the disk before the checksum/clone check ever ran. Fixed with `head -c`
between `zstd -dc` and `tar -x` in the same pipe -- the archive file itself
is still read exactly once, matching this function's own existing
reasoning about checking a real pipe rather than a process substitution --
so an oversized decompressed stream is cut off before `tar` writes past
the cap; the existing `pipefail` handling turns tar's resulting "unexpected
EOF" into the function's own failure, same as any other extraction
failure. 4 GiB default (`OMABACKUP_RESTORE_MAX_BYTES` to override) --
generous for what this tool actually backs up (this repo's own dotfiles
archive measures ~1MB) while still bounding the worst case to a fixed
number. Also bounds the worst-case tar member count, since every entry
costs at least one 512-byte header in the exact stream the cap applies to
-- no separate member-count check was needed on top of it. Verified live:
the 50MB bomb above, under a 1MB test cap, left disk usage at ~999KB, not
50MB. 5 new regressions in `test/bundle.test.sh` (57 total): the fixture
really is lopsided (archive < 10KB, decompressed > 40MB), the bomb is
refused and bounded, a real legitimate bundle far under the cap still
extracts cleanly, and `restore` itself refuses a bomb artifact the same
way it refuses any unextractable one.

**2. `Panel.qml:594-668,718-824` -- QuickShell's own `Process` has no
group-kill, and `StdioCollector` has no size cap.** Design consultation
(`herdr-ask` round `omabackup-11`) before any QML was written, since this
touches production UI code with no live QuickShell/Wayland environment to
test interactively in this session by hand -- both reviewers gave
substantive, partly-converging, partly-diverging positions; `omabackup-rev`
proposed wrapping in `timeout`, `omabackup-rev-2` proposed reusing
`bin/omabackup-tui`'s own already-hardened `_group_pgid_wait`/
`_stop_group` via a new subcommand instead of a second QML implementation.
Confirmed directly against `quickshell-mirror/quickshell`'s own source
(the 0.3.1-1 build installed on this machine): `process.cpp` shows
`running = false` calls `QProcess::terminate()` and `signal()` calls a
bare `kill(pid, signal)` -- both target one PID, never a group; a timed-out
`verify`/`status`/`sync`/`collect`/enable-disable that was itself blocked
on a `git`/`rsync` child left that child orphaned. `datastream.hpp`/`.cpp`
confirm `StdioCollector` appends every chunk to one `QByteArray` forever,
no cap anywhere.

Live-verified the one premise both reviewers flagged as needing it
(`omabackup-rev-2`, explicitly: do not merge before checking) rather than
assuming: a throwaway, isolated `qs -p <probe>.qml` (no panel config
touched) confirmed QuickShell's own `Process`-spawned children do NOT get
their own process group (`ps -o pid=,pgid=` showed the two differ) --
exactly what makes `setsid --` in front of a command work as designed (a
caller that is not already a process-group leader is what makes `setsid`
exec in place rather than fork, per its own manual page).

Fixed, synthesizing both reviewers' positions rather than picking one
wholesale:

- **Process-group containment**: a new internal subcommand,
  `omabackup kill-group <pid>`, reusing the shape of
  `bin/omabackup-tui`'s own hardened group-kill logic rather than a second
  implementation in QML with no test suite exercising it (`omabackup-rev-2`'s
  recommendation). Stricter than the tui wrapper's own version on purpose:
  requires `pgid == pid` (the target really is its own group's leader)
  rather than accepting any pgid that is merely not the caller's own --
  correct because this subcommand is always invoked well after the target
  started (no fork-vs-exec race to accommodate, unlike the tui wrapper's
  own narrow post-fork window). Also refuses `pgid == 1` explicitly, found
  while writing its own test: `kill -- -1` is not "process group 1", it is
  POSIX's own broadcast case ("every process the caller has permission to
  signal") -- caught and fixed before ever exercising it for real, not
  discovered by running it. `verify`/`status`/`sync`/`collect`/
  enable-disable's own `command` in Panel.qml is wrapped in `setsid --`;
  `busyTimeoutTimer`'s `onTriggered` now calls `root.killGroup(pid)` with
  the PID captured in the same statement `timedOut` is set, before
  `running = false` (which reads `processId` back as `null`). 8 new
  regressions in `test/panel.test.sh` covering the subcommand directly
  (group-kill success including the spawned child, the own-group-leader
  guard's fallback to single-pid, non-numeric-pid rejection, the pgid-1
  broadcast guard via isolated `ps`/`kill` function stubs -- never a real
  `kill -1`, the manifest exemption), plus a new headless QuickShell probe
  (`test/qml/timeout-kills-descendant.qml`, matching this file's own
  established `qs -p` probe methodology) proving the QML wiring itself --
  not just the subcommand in isolation -- actually reaches and kills a
  descendant process.
- **Output byte cap**: `omabackup-rev-2`'s stronger argument, verified
  directly against `datastream.cpp` rather than taken on its own premise --
  `SplitParser`'s default `\n` delimiter would not have helped the actual
  hot path (`verify --json`/`status --json` are single-line JSON, so the
  delimiter is never reached until the stream ends, same as
  `StdioCollector`) -- confirmed `SplitParser { splitMarker: "" }` emits
  every chunk immediately via `read()` and never buffers internally
  (`datastream.cpp`'s own empty-marker branch, read directly). `verifyProc`/
  `statusProc`'s `stdout` uses that, feeding a new
  `root.accumulateCapped(proc, chunk)` that owns the actual 256 KiB cap
  (`root.maxOutputBytes`), latches a distinct `outputCapped` flag once
  crossed (checked before `timedOut` in `onExited`, so a truncated buffer
  never reaches `applyReport`/`applyStatus` as though it were valid JSON),
  and kills the process the same way a timeout does (group and all, via
  `killGroup`) rather than merely stopping this function's own
  accumulation while the process keeps running. Documented honestly as a
  consumer-side (QML) cap using JS string length (UTF-16 units), not a
  byte-exact producer-side guarantee -- `omabackup-rev-2`'s own explicitly
  acceptable fallback when a byte-exact guarantee is not required, chosen
  over restructuring `bin/omabackup`'s two separate JSON-output sites
  (`report()` for verify, a second inline `jq -n` call for status) into a
  producer-side cap, given the added risk of touching well-established
  reporting code for a lower-confidence attack surface: verify/status read
  only this machine's own local, bounded configuration, never
  attacker-controlled input the way `restore`'s artifact is. Buffers and
  the latch are reset at the start of every run (`refresh()`), not just on
  exit, so a capped run does not read as capped forever. 1 new headless
  probe (`test/qml/output-cap-stops-accumulating.qml`): a well-formed
  small output survives byte-for-byte, a 4000-byte single-line (no
  newline at all) output past a 1000-byte test cap latches
  `outputCapped`, stops growing, and triggers the kill path.
- **Not applied to `sync`/`collect`/`switchProc`'s `stderr` collectors**:
  `omabackup-rev-2` pushed back on how this was first framed here (round
  omabackup-25) -- worth stating precisely rather than as an open
  question implying there is a security boundary between them. The
  declared threat model is a compromised or malfunctioning CLI; that
  model does not distinguish stdout from stderr, and these three
  `errBuffer` collectors are the exact same uncapped `StdioCollector` as
  everything else was before this fix -- a CLI that floods stderr in a
  loop grows the panel's memory exactly the same way. This is a
  **triage decision**, not a principled split: `verify`/`status`'s stdout
  was the specific single-line-JSON hot path both reviewers' arguments
  were actually about, so it went first. The other three remain the same
  exposure this whole entry describes, just not yet covered -- see "Open
  questions" below; the same `accumulateCapped`/`SplitParser` pattern
  extends to them directly.
- Full suite: **1180 passed, 0 failed** as of this entry; see round
  `omabackup-25` below for what a real review round found on top of it.

### Review round `omabackup-25`: a process-group suicide bug, a race the whole fix existed to close, and a `head -c` sign flip

`herdr-review` on the process/output hardening above found six real
problems, one from `omabackup-rev-2` and five from `omabackup-rev` --
the two most severe both live-reproduced, not just reasoned about:

- **CONFIRMADO, most severe -- `omabackup-rev-2`'s finding, `omabackup-rev`
  independently found the same class one branch over** -- `cmd_kill_group`
  accepted `0` (and, separately, `1`) as a numeric pid. For `0`: `ps -p 0`
  produces no valid pgid, so `_kg_stop_group` falls to its single-pid
  branch and runs a bare `kill -TERM "$pid"` -- and `kill(2)` gives pid `0`
  its own POSIX special case, distinct from the `-1` broadcast this file
  already guarded: it signals **every process in the caller's own process
  group**. Since `omabackup kill-group` shares QuickShell's own group
  whenever invoked normally (the exact premise `setsid --` exists to
  escape), `kill-group 0` would have SIGTERM'd the whole panel/bar.
  Reproduced live, twice: `omabackup-rev-2` in an isolated session with a
  sentinel process; this session again, independently, in a `setsid --wait`
  session whose own test script died mid-run without reaching its own
  final `echo` -- not merely predicted. For `1`: a legitimate pid
  (init/systemd) that `_kg_stop_group`'s own `pgid != 1` guard correctly
  refuses as a GROUP target, but that refusal falls through to the same
  single-pid branch, which would run `kill -TERM 1` against the real init
  process. Fixed by tightening `cmd_kill_group`'s own input validation to
  `^[1-9][0-9]*$ && "$pid" != 1`, rejecting both before `_kg_stop_group`
  -- and therefore before any `ps`/`kill` at all -- ever runs. 2 new
  regressions in `test/panel.test.sh`, both against the real subcommand:
  pid 0 in an isolated `setsid` session with a sentinel (dies mid-run
  pre-fix, completes normally post-fix); pid 1, safe to test directly
  since the fix rejects it before any signal is ever sent.
- **CONFIRMADO-shaped, `omabackup-rev`'s finding -- the fix's own async
  helper raced against a direct kill of the same target.** `killGroup()`
  only *starts* a separate `Process` (bash, then `lib/*.sh` sourcing, then
  its own `ps` lookup) -- not instant. Immediately after starting it, the
  SAME calling code also set `proc.running = false` on the target
  directly. If the direct kill reaped the leader first, the helper's own
  `ps -o pgid= -p <pid>` lookup then found nothing (the pid was already
  gone), fell through to a no-op single-pid signal, and the descendant --
  the entire reason this mechanism exists -- was never reached.
  `test/qml/timeout-kills-descendant.qml`'s own stand-in killer (an inline
  `sh -c 'kill -TERM -"$1"'`, near-instant) could not have caught this: it
  never raced the real subcommand's actual startup latency. Fixed by
  removing every direct `proc.running = false` from `busyTimeoutTimer` and
  `accumulateCapped` -- `killGroup()`'s own eventual signal is now the
  ONLY thing that ever touches the target, so there is nothing left to
  race, at any speed; QuickShell still detects the real exit and fires
  `onExited` regardless of who signaled it. The probe was rewritten to
  call the REAL `bin/omabackup kill-group` subcommand instead of a
  stand-in (confirmed live: the probe reproduces `PARENT_GONE`/
  `CHILD_ALIVE` -- the exact orphaning `omabackup-rev` described -- when
  pointed at the OLD racy shape, and `PARENT_GONE`/`CHILD_GONE` against
  the fix).
- **`omabackup-rev`'s P1** -- the byte cap only ever covered `verify`/
  `status`'s stdout; every stderr channel across all five processes
  (including `verify`/`status`'s own) stayed on unbounded `StdioCollector`.
  The declared threat model (a compromised or malfunctioning CLI) does not
  distinguish stdout from stderr -- a `git`/`rsync`/hook writing rapidly
  to stderr exhausts panel memory the same way, and could do it before the
  45s timeout ever catches it, `omabackup-rev`'s own words, potentially
  taking the whole bar down with it. Fixed by extending
  `accumulateCapped`/`SplitParser{splitMarker:""}` to all five processes'
  stderr too (generalized to take a `field` parameter -- `"buffer"` or
  `"errBuffer"` -- so stdout and stderr on the same process share one
  `outputCapped` latch). Found and fixed in the same pass: `errBuffer` was
  never reset between runs (`StdioCollector`'s old
  `onStreamFinished: proc.errBuffer = text` replaced the whole string
  every time, so it never needed one; the new incremental
  `proc[field] += chunk` does, or a failed run would show the PREVIOUS
  run's stderr prepended to its own) -- reset alongside `buffer`/
  `outputCapped` everywhere a run starts. `externalProc` (the detached TUI
  launcher) intentionally excluded, same reasoning both reviewers already
  agreed on for its group-kill exemption.
- **`omabackup-rev`'s P2, real, live-verified** -- `lib/bundle.sh`'s
  `OMABACKUP_RESTORE_MAX_BYTES` override reached `head -c` completely
  unvalidated. GNU `head -c` gives a **leading minus its own opposite
  meaning**: `-N` means "all but the last N bytes", not "the first N
  bytes" (confirmed live: `printf '0123456789' | head -c -1` prints all
  but the final byte). `OMABACKUP_RESTORE_MAX_BYTES=-1` would have turned
  the cap into "everything except the last byte" -- functionally
  unlimited for anything this function extracts. Fixed by validating the
  override as a canonical positive decimal (`^[1-9][0-9]*$`) before use,
  falling back to the safe 4 GiB default for anything else -- negative,
  empty, non-digit, a leading `+`, or a leading zero. 7 new regressions in
  `test/bundle.test.sh`: six non-canonical values (`-1`, `-0`, empty,
  `abc`, `+9999999999`, `007`) each confirmed to fall back to exactly
  `4294967296`, not reach `head -c` at all.
- **`omabackup-rev`'s P2, documented not fixed** -- `SplitParser`'s
  empty-marker branch converts each raw chunk to a `QString`
  independently and does not retain incomplete trailing bytes for the
  next chunk (confirmed against `datastream.cpp`'s own empty-marker code
  path). A multi-byte UTF-8 character split across two separate reads can
  arrive as replacement characters before `accumulateCapped` ever sees
  it; `jq` does not ASCII-escape non-ASCII output by default, so a real
  path, hostname, or label could in principle be corrupted this way.
  Fixing this correctly needs the cap to live in the producer
  (`bin/omabackup` itself, operating on whole, already-decoded strings)
  rather than the consumer -- a larger redesign than this round of fixes
  took on, given it was already past a lot of ground for one pass.
  Documented in `Panel.qml`'s own `accumulateCapped` comment and in "Open
  questions" below, not silently left uncovered.
- **`omabackup-rev`'s P3, already independently found and fixed from
  `omabackup-rev-2`'s own P3 in the same round** -- both `onExited`
  handlers checked `timedOut` before `outputCapped`, opposite of what
  their own comments claimed, so a run capped for output size could still
  report "timed out" if `busyTimeoutTimer`'s `running`-based guard fired
  in the same narrow async window (this file's own already-measured,
  not-synchronous `exited` delivery). Fixed by swapping the check order in
  both, clearing both flags atomically in the `outputCapped` branch.
- Full suite: **1191 passed, 0 failed**.

### Review round `omabackup-26` (correction round 2 of 2, verifying round omabackup-25's fixes): a residual dead-leader gap, and two test-quality gaps

`herdr-review` on round-25's fixes found four more problems (all from
`omabackup-rev`) and, from `omabackup-rev-2`, an explicit direct answer to
the question this round's own dispatch asked ("does anything here block
considering this done") plus two lower-severity findings of their own:

- **`omabackup-rev-2`'s explicit answer**: **no**, nothing in their review
  should block this. Both of `omabackup-rev-2`'s own findings this round
  are P3, and neither is a blocker -- both are side effects of otherwise-
  correct fixes (see below).
- **`omabackup-rev`'s P1, real and fixed** -- the async `kill-group`
  helper can still miss the whole group if the setsid-wrapped LEADER
  exits (on its own, quickly) before the helper's own startup (bash, then
  sourcing several `lib/*.sh` files) reaches its `ps -o pgid= -p "$pid"`
  lookup: once that specific pid is gone, `ps` finds nothing, and the old
  code fell through to a no-op single-pid signal against an already-dead
  pid -- never trying the group at all, orphaning any child the leader
  left behind. Fixed by no longer rediscovering the group id via `ps`:
  every legitimate caller `setsid`-wraps its target first, so the
  captured pid IS its own group id by construction, and that id keeps
  meaning the same thing even after the specific leader process exits, as
  long as any other member (an orphaned child) is still alive in it --
  `kill -0 -- "-$pid"` asks exactly that, needing no live leader to
  answer. The own-group and pid-0/1 guards move to compare directly
  against `$pid` instead of a `ps`-derived value; `_kg_stop_group` no
  longer calls `ps` for the target at all (only for its own pgid, to
  check the own-group refusal). 4 new regressions in `test/panel.test.sh`:
  `_kg_stop_group` called directly with 0 and 1 (bypassing
  `cmd_kill_group`'s own validation, proving the second guard holds on
  its own too), and the actual dead-leader case reproduced directly (a
  `setsid`-wrapped leader that forks a child and exits immediately,
  confirmed dead before `kill-group` is even invoked, not raced) --
  `kill-group` still reaches the child.
- **`omabackup-rev`'s P2, test-quality, fixed** -- `test/qml/
  output-cap-stops-accumulating.qml` had drifted: it defined its own
  local copy of `accumulateCapped`/`killGroup` for isolation, but that
  copy still matched an EARLIER shape of the real functions (a direct
  `proc.running = false`, a 2-argument signature) -- silently passing
  while testing behavior Panel.qml no longer has. Re-synced to the
  current 3-argument (`proc, field, chunk`) shape and the no-direct-kill
  design, with an explicit comment that this is a hand-maintained mirror,
  not an import, and will drift again if `Panel.qml`'s own functions
  change without this file being updated too -- moving them to a shared
  `.js` module Panel.qml would import was judged out of scope for this
  round. Separately, `test/qml/timeout-kills-descendant.qml` used fixed
  `/tmp` filenames (risking a stale file from an interrupted or
  concurrent run being read as this run's own) and treated `kill -0 ""`
  on an empty/missing pid file the same as "confirmed dead" -- a
  precondition failure (the target never starting, the pid files never
  being written) could have silently read as success. Fixed: unique
  per-run filenames (`Date.now()` plus a random suffix), and the checker
  now requires both pid files to hold an actual decimal pid before
  treating either as meaningful, reporting a distinct
  `PARENT_PID_MISSING`/`CHILD_PID_MISSING` otherwise rather than folding
  into the same result as "gone."
- **`omabackup-rev-2`'s P3, documented not fixed** -- `killGroup()`
  starting a Process is now the ONLY path that ever stops a timed-out or
  output-capped target (round omabackup-25's own fix for the race
  `omabackup-rev` found). But if that helper Process fails to even start
  (`killer.running = true` never actually execs, for whatever reason),
  nothing recovers: `onExited` never fires, and `checking`/`syncing`/
  `busy` stay stuck forever -- the panel would show every action disabled
  with no way out. Before round omabackup-25, `running = false` was a
  synchronous, always-succeeding action inside the panel's own process;
  the fix traded a real race for removing that guaranteed fallback.
  `omabackup-rev-2` rates this narrow (`root.cli` is a path `resolveProc`
  already validated once and never clears, so a failed `exec` of it is
  unlikely) and suggests a specific, race-safe recovery: re-arm
  `busyTimeoutTimer` once (or a second, short timer) after the first
  timeout, and on THAT second firing, if the process is still `running`,
  fall back to a direct `proc.running = false` -- which by then does NOT
  reopen the original race, since the race was specifically "a direct
  kill emitted immediately, before the helper's own `ps` lookup runs";
  one emitted seconds later gives the helper every chance first. Not
  implemented this round (see "Open questions" below) -- a genuine new
  behavioral change on top of an already-large round of fixes, better
  reviewed on its own than folded in under this round's budget.
- **`omabackup-rev-2`'s P3, documentation fixed** -- the round-25 UTF-8
  deferral note was written describing the JSON stdout channel
  specifically, but round 25 itself extended the same `SplitParser`/
  `accumulateCapped` pattern to all five processes' stderr in the same
  pass -- and stderr is where human-readable error text carrying real
  user paths lives, if anything MORE likely to be non-ASCII than jq's own
  JSON, not less. Neither document connected the two decisions. Fixed:
  `Panel.qml`'s own comment on `accumulateCapped` now says the exposure
  spans all five stderr channels too, not just the original two JSON
  ones; not a behavior change, a scope correction to the existing note.
- Full suite: **1194 passed, 0 failed**.
- This is correction round 2 of the (separate, fresh) 2-round budget for
  round omabackup-25's own findings; `omabackup-rev-2` gave an explicit
  answer that nothing found this round should block considering the work
  done, and the one item deliberately not fixed
  (`omabackup-rev-2`'s backstop-timer suggestion) is reported to the user
  below rather than taken to a further round.

### Both open items from rounds omabackup-25/26, arbitrated by `omabackup-scout`

The user asked for `omabackup-scout` (this workspace's read-only arbiter
agent) to decide the two items above rather than deciding either alone.

- **UTF-8 corruption in `SplitParser`'s empty-marker mode**: decided
  **accept the documented state, do not move the cap to the producer
  now**. Scout's reasoning: the QML-side cap already achieves its actual
  security goal (bounded panel memory); the residual defect only rarely
  corrupts DISPLAYED text or could make `xdg-open` fail on a mangled
  path -- it does not alter what any command does or write bad data.
  Moving the cap to the producer would mean a cross-cutting redesign
  spanning two JSON stdout channels and five stderr channels,
  disproportionate to a cosmetic impact. This directly resolves
  `omabackup-rev`'s P2 (wanted a real fix) versus `omabackup-rev-2`'s P3
  (cosmetic, documentation-only) severity disagreement from round
  omabackup-25/26 -- both were reasoning from the same facts, genuinely
  disagreeing only on how much the cosmetic impact was worth fixing now.
- **`killGroup()`'s missing fallback if its helper Process never actually
  stops the target**: decided **implement the two-stage backstop now**.
  Scout's reasoning: permanently locking `busy` (every panel action
  disabled, no recovery short of restarting the panel) is a liveness
  failure with no internal recovery path at all -- categorically worse
  than a narrow race window, regardless of how rarely the helper actually
  fails to start. A short second timer that only acts if the helper
  genuinely did not resolve the target is small and safe; explicitly
  confirmed safe against round omabackup-26's own fix specifically
  (`_kg_stop_group` no longer needs to find a *live* leader via `ps` --
  it trusts the setsid-captured pid as the group's own id directly, so a
  delayed fallback has nothing left to race against).
- **Implemented**: `killGroup(proc)` now takes the whole process object
  (not just its pid, needed so the backstop can check `proc.running`
  later) and arms a 3-second one-shot `Timer`, created the same way the
  helper `Process` already is, alongside spawning the helper. On firing,
  if the target is somehow STILL `running`, it falls back to a direct
  `proc.running = false` -- QuickShell still detects the real exit and
  fires `onExited` regardless of who or what actually stopped the
  process. Does not fire early or interfere when the helper already
  succeeded (the target is no longer `running` by the time the timer
  checks). 1 new headless probe,
  `test/qml/killgroup-backstop-rescues-stuck-helper.qml`: one target
  whose "helper" is a plain `true` (starts, does nothing, standing in for
  a helper that never signals anything at all) is still recovered by the
  backstop; a second target alongside it, whose helper is a real,
  working `kill`, is unaffected by the backstop existing at all.
  Confirmed against a variant with the backstop code removed that the
  broken-helper target stays stuck (`running` never becomes `false`) --
  fail-before/pass-after, not just a passing assertion.
- Full suite: **1195 passed, 0 failed**.

### Maintainer re-review of `fc9f51a`: a member-count bomb the byte cap's own math didn't actually close

`HANCORE-linux` re-reviewed the pushed commit directly on issue #3968 and
confirmed the panel fix and byte ceiling both address the prior findings,
but found one more real gap in `lib/bundle.sh:510-535`: this file's own
comment had claimed the byte cap "also caps the worst-case entry count at
roughly BYTES/512" -- true as stated, but nobody had actually done the
division. `4294967296 / 512 = 8,388,608` -- not a meaningfully tight bound.
An archive of that many empty files (header-only entries, no content
blocks) stays nowhere near the byte ceiling while exhausting inodes and
keeping extraction busy far longer than any real restore would --
"consume millions of inodes... without approaching the byte limit," in
the maintainer's own words.

Fixed with a second, independent ceiling: `tar -xv`'s own member-by-member
progress (one line per extracted file, confirmed live to go to stdout, not
stderr) feeds a trailing `awk` that counts lines and exits 1 the instant
the count passes `OMABACKUP_RESTORE_MAX_MEMBERS` (default 100,000 --
generous against this repo's own ~1,200-file artifact, same reasoning as
the byte default). GNU tar has no native entry-count limit to reach for
instead. Once `awk`'s read end closes, `tar`'s next attempt to write
another progress line gets SIGPIPE and dies -- measured live, twice, not
assumed: 5,000 empty-file members capped at 50 stopped at 51 actually
extracted; 100,000 members capped at 1,000 stopped at 1,002, in four
milliseconds. Not exact -- tar can have a little more already in flight
when the pipe closes -- but bounded to a small, fixed overshoot instead of
the millions the byte-only cap would have let through. Confirmed live that
bash's `pipefail` still correctly reports a middle-stage failure even when
the pipeline's own last stage (`awk`) exits 0 -- the four-stage pipe (zstd
| head | tar | awk) needed this checked directly, not assumed to still
hold from the two- and three-stage cases already relied on elsewhere in
this file.

Found and fixed while writing this entry, before it ever reached a test:
an actual typo (`// closes` instead of `# closes`) in the explanatory
comment above `_zstd_extract`, which `bash -n` alone did not catch since a
bare `//` is syntactically a valid (if semantically wrong) simple command,
not a parse error.

12 new regressions in `test/bundle.test.sh` (89 total): the many-tiny-files
fixture confirmed to stay under 50KB on disk while carrying 10,000 members
(proving the fixture is genuinely a member-shaped bomb, not a byte-shaped
one); `_zstd_extract` refusing it under a lowered cap with disk usage
bounded near the cap, not the full 10,000; a real, legitimate bundle far
under the member cap still extracting cleanly; `restore` itself refusing a
member bomb the same way it refuses any unextractable artifact; six
non-canonical `OMABACKUP_RESTORE_MAX_MEMBERS` override values (mirroring
the byte override's own validation tests exactly) all falling back to the
safe default.

Full suite: **1207 passed, 0 failed**.

### Review round `omabackup-27`: a stale-backstop bug, a directory-amplification bypass of the member cap, and a silent `TAR_OPTIONS` bypass

`herdr-review` on the backstop timer (added after `omabackup-scout`'s
arbitration above) and the member-count cap (added after the maintainer's
own re-review of `fc9f51a`, below) found two real P1s from `omabackup-rev`
and two P2s. `omabackup-rev-2`'s own verdict for this round did not
complete: mid-review, they were directly interrupted by the user in their
own pane over an `rm -rf ./*` embedded in a test command they were about
to run, and the round was left there rather than re-dispatched -- this
round's fixes rest on `omabackup-rev`'s findings alone; `omabackup-rev-2`'s
own independent pass on this specific diff is still open.

- **P1, `Panel.qml` -- the backstop timer could kill a brand new run, not
  just the stale one it was armed for.** `verifyProc`/`statusProc`/
  `syncProc`/`collectProc`/`switchProc` are singleton `Process` objects,
  reused across runs (`refresh()`/`syncNow()`/etc. all set `running =
  true` again on the SAME object). The backstop's own callback only
  checked `proc.running`, not which run it was watching: if the helper
  killed the OLD run quickly and the operator started a brand NEW run of
  the same object within the backstop's own 3-second window, the stale
  backstop would see the new run as "still running" and kill it directly
  -- a single-PID kill capable of reopening the exact descendant-orphaning
  problem the whole mechanism exists to close, on a run it was never armed
  for. Fixed by also comparing `proc.processId` against the pid captured
  when that specific backstop was created -- a no-op for any run other
  than the one it is actually watching. New headless probe,
  `test/qml/killgroup-backstop-ignores-stale-run.qml`, driven by
  `runningChanged` rather than fixed delays: kills a first run, starts a
  second the instant the first is observed dead, and confirms the second
  survives past the stale backstop's own window. Confirmed
  fail-before/pass-after against the un-fixed comparison (the second run
  died too, `deathCount=2`).
- **P1, `lib/bundle.sh` -- the member-count cap counted tar's own
  progress lines, not the filesystem objects extraction actually
  creates.** GNU tar silently creates every missing intermediate
  directory a member's path implies, and none of those auto-created
  directories get their own line in `-v`'s progress output -- only the
  one explicit member does. Confirmed live: a SINGLE crafted member at a
  500-level-deep path (built with `tar --transform`, remapping a flat
  file's name, since a real filesystem would need the directories to
  already exist first) produced exactly one progress line but created
  502 real filesystem entries on extraction. A flat per-member cap read
  that as "1", nowhere near any reasonable ceiling regardless of how deep
  the path actually went -- the scalable version of this attack is many
  members, each moderately deep, none individually alarming. Fixed with
  a weighted cost per member (`1 + slash count in the reported path`)
  instead of a bare count, deliberately not deduplicated against shared
  prefixes between siblings (that would need an unbounded set of seen
  paths to track precisely -- itself a resource an adversarial archive
  could grow without bound; a conservative per-member estimate needs no
  such structure). A flat archive of shallow files behaves exactly like
  the original bare-count cap. A new, separate `OMABACKUP_RESTORE_MAX_DEPTH`
  (default 64) additionally refuses any SINGLE member whose own path is
  absurdly deep outright. Documented honestly, not glossed over: for the
  single-pathological-member case specifically, tar fully extracts one
  member -- parent directories included -- before it ever prints that
  member's own progress line, so detection necessarily comes after that
  one entry's damage, not before it; bounded regardless by the OS's own
  `PATH_MAX`, not by how many times an attacker repeats the pattern. 6
  new regressions in `test/bundle.test.sh`: the deep-path fixture
  confirmed to genuinely be one member with 500+ `/` characters in its
  own path; `_zstd_extract` refusing it under the depth guard; a real,
  legitimately-nested path (a handful of levels) still extracting
  cleanly; six non-canonical `OMABACKUP_RESTORE_MAX_DEPTH` override
  values falling back to the safe default.
- **P2, `lib/bundle.sh` -- an inherited `TAR_OPTIONS` environment
  variable could silently defeat the member cap entirely.** GNU tar
  prepends `TAR_OPTIONS`'s contents to its own argv; confirmed live that
  `TAR_OPTIONS=--index-file=/dev/null` redirects `-v`'s progress output
  away from stdout completely, so the counting `awk` reads EOF
  immediately, counts zero, and every member extracts with no cap in
  effect at all -- regardless of how `OMABACKUP_RESTORE_MAX_MEMBERS`/
  `_MAX_DEPTH` are configured. Fixed with `env -u TAR_OPTIONS` (does not
  inherit the variable at all) AND an explicit `--index-file=/dev/stdout`
  placed after it (confirmed live that an explicit option wins over a
  prepended one, the ordinary last-one-wins rule for a single-valued tar
  option) -- kept alongside `env -u`, not instead of it, since relying on
  option-ordering precedent alone is a thinner guarantee than simply not
  inheriting the variable. 1 new regression in `test/bundle.test.sh`:
  the many-tiny-files bomb from the member-count fix, re-run with
  `TAR_OPTIONS='--index-file=/dev/null'` set, still refused and still
  bounded.
- **P2, `test/bundle.test.sh` -- the member-count bomb fixture's own
  build steps were not checked for success.** The file-creation loop and
  the `tar | zstd` pipeline building the many-tiny-files fixture had no
  exit-status checks; a silently-failed fixture (disk full, a corrupted
  write) could have left an empty or missing archive, and the
  assertions after it would still have read as "small", "refused", and
  "bounded" for the wrong reason -- never reaching the real counting
  pipeline at all. Fixed: each fixture-building step now fails loudly if
  it fails, and a real listing of the built archive (not the loop's own
  upper bound) asserts the true member count (10,001 -- 10,000 files
  plus the directory entry itself), proving the fixture actually is what
  the test claims rather than assuming the build commands worked.
- Also found and fixed while writing the fix, before any test ever
  touched it: a literal typo (`// closes` instead of `# closes`) in the
  explanatory comment above `_zstd_extract`'s own byte-cap section, which
  `bash -n` alone did not catch (a bare `//` is syntactically a valid, if
  semantically wrong, simple command, not a parse error).
- Full suite: **1222 passed, 0 failed**.

**`omabackup-rev-2` completed their own round-27 verdict afterward,
independently: `APPROVE`, no new findings.** Their review had been left
mid-task (the `rm -rf ./*` interruption above); after redoing their own
tests safely (a fresh `mktemp -d` per extraction, zero removals -- the
old, abandoned scratch directory was deleted only afterward, with the
user's explicit go-ahead), they confirmed:

- **The backstop bug independently**, by reading the code alone, before
  seeing this document's own fix -- the exact same P1 `omabackup-rev`
  found, described down to the same realistic trigger sequence (timeout
  fires, operator clicks "Check again" within the 3-second window, the
  stale backstop kills the healthy new run). Verified the fix already in
  the file matches what they would have proposed.
- **No bypass of the member/depth cap via a newline in a member's own
  name** (question 2 from the round-27 request): GNU tar's default
  quoting escapes an embedded `\n` as the literal two characters `\`+`n`
  in `--index-file`'s output, keeping one progress line per member --
  tested across quoting styles (`literal`/`shell`/`escape`, all
  consistent) and entry types (regular, directory, hardlink, symlink,
  FIFO, and a 250-character name needing a GNU extension header -- 7
  members, 7 lines). A genuine side finding: `env -u TAR_OPTIONS` (added
  for the `/dev/null`-redirect bypass) turns out to ALSO be load-bearing
  here -- `TAR_OPTIONS="--quoting-style=literal"` turns escaping off and
  splits one member across two lines (6 members read as 7). Harmless for
  the count specifically (it overcounts, so the cap fires earlier, not
  later) but worth keeping documented so the `env -u` is never removed
  later on the mistaken belief it only mattered for the other bypass --
  added to the comment above `_zstd_extract`.
- **A SIGPIPE-truncated extraction does not leave an observable partial
  last file** (question 3): tested with 30 MiB-sized files and a low cap
  -- tar died from SIGPIPE between complete members, not mid-write, and
  every file on disk measured exactly its real size. More load-bearing
  than that specific test result, though: all three of `_zstd_extract`'s
  own callers already `rm -rf` the destination directory on any failure,
  so nothing downstream ever observes a failed extraction's contents at
  all, partial or not -- the cap failing is what makes this question
  moot regardless of buffering specifics.
- **One no-severity nit**: `OMABACKUP_RESTORE_MAX_MEMBERS`'s own name
  suggests a flat count, but it governs the weighted cost described
  above -- a path nested one level deep already costs 2 per member, not
  1. The internal comment already explained the weighting; added a
  sentence to the override's own user-facing documentation too, so
  raising the value further than the literal member total suggests is
  understood as sometimes legitimately necessary, not a sign something
  is wrong.
- Their own independent `./test/run.sh` matched exactly: **1207 passed,
  0 failed** (the count at the time their review started, before this
  session's own subsequent full-suite runs above).

Full suite after both documentation additions: **1222 passed, 0
failed**.

### A requirement from the maintainer's own comments, missed until re-reading them closely: an extraction-time ceiling

Two things the maintainer had already asked for, in writing, in prior
comments on issue #3968, were not (fully) acted on the first time --
found on a careful re-read the user explicitly asked for, not a new
review round:

- Their SECOND comment (on `cd4857e`) already said "without
  compressed/uncompressed byte **and member** limits" -- the member cap
  did not land until round omabackup-25's follow-up, a full round later
  than it could have.
- Their THIRD comment (on `fc9f51a`) asked to "enforce a separate
  practical member-count **(and extraction-time)** ceiling" -- the
  extraction-time half was never implemented, and the reply comment sent
  back didn't even mention it.

Fixed now: `_zstd_extract`'s entire 4-stage pipe (`zstd | head | tar |
awk`) is wrapped in `timeout`, a wall-clock ceiling independent of the
byte/member/depth ceilings, which only bound WHAT gets written, not HOW
LONG getting there can take on a machine whose disk or filesystem this
project has no visibility into. `timeout` without `--foreground` creates
its own process group for the command it launches and signals that whole
group on expiry (the same fact already relied on for Panel.qml's own
`kill-group` design, cited there against the coreutils source) -- so
timing out here reaps zstd/head/tar/awk together, not just whichever
process `timeout` directly spawned. The pipe itself moved into a
`bash -c` child (so `timeout` has one process to launch and manage), with
every value it needs -- archive path, byte cap, dest, member cap, depth
cap, and the awk program text itself -- passed as positional arguments
rather than interpolated into the script string, keeping the whole thing
to one level of quoting. `OMABACKUP_RESTORE_TIMEOUT_SEC` (default 120s)
follows the exact same validation discipline as the other three
overrides.

Verified live, not just by reading `timeout`'s own man page: a real,
valid, tiny archive fed through a held-open FIFO one byte at a time with
a real delay between each (simulating a slow disk without needing one)
was killed at almost exactly a configured 2-second ceiling (`124`, GNU
coreutils' own timeout exit code; measured wall-clock `2.002s`, not the
full slow-write duration), with zero surviving zstd/tar/awk processes
afterward -- confirming the whole group, not just one stage, actually
gets reaped.

Found and fixed in the same pass: `timeout` is a genuinely new
dependency this introduces (part of the same GNU coreutils package as
`head`/`tail`/`mv`/`cp`/`chmod`, already required elsewhere, so free to
actually depend on) -- `test/deps.test.sh`'s own `DEPS_CORE` list, the
project's canonical declaration of every tool it legitimately expects,
did not include it, and a restricted-PATH test that deliberately excludes
only `hostname` broke on the new, unanticipated `timeout: command not
found`. Fixed by adding `timeout` to that list, and to `require_tools` at
every call site that can reach `_zstd_extract` (`cmd_bundle`, `cmd_push`,
`cmd_restore`) -- a clean, explicit "missing tool" message up front
instead of a confusing mid-pipe failure if it is ever genuinely absent.

9 new regressions in `test/bundle.test.sh`: the slow-FIFO scenario above
(one for the timeout firing, one for the whole process group being gone
afterward); a real, legitimate bundle extracting cleanly under a short
but reasonable configured ceiling; six non-canonical
`OMABACKUP_RESTORE_TIMEOUT_SEC` override values each falling back to the
safe default.

Full suite: **1233 passed, 0 failed**.

### Round omabackup-28 review of the extraction-time ceiling: a real gap in it, closed

`herdr-review` dispatched on the extraction-time-ceiling work above.
`omabackup-rev` found one P1, since fixed; `omabackup-rev-2` found two P3s
(also fixed) and confirmed the positional-parameter quoting airtight
against hostile paths (embedded quotes, tabs, newlines, a leading `-`
failing closed) with no new bypass.

- **P1 (`omabackup-rev`) -- the nested `timeout` process group escapes
  the caller's own supervision.** `timeout` without `--foreground`
  creates its own PGID for the pipe it launches, separate from whatever
  group the real caller (`bin/omabackup-tui`'s `CLI_PGID` tracking, or a
  bare terminal's own Ctrl-C) would signal. Reproduced live with real
  PIDs: a `TERM` sent to the simulated CLI's own process group left both
  `timeout` and its child alive; an `INT` on the outer group left the
  waiting shell's trap un-run after a full second. Fixed by having
  `_zstd_extract` itself forward HUP/INT/TERM into the nested group: save
  any pre-existing trap for each signal (`trap -p`, the same idiom
  `lib/tui.sh`'s `tui_read_line` already uses), install a temporary
  forwarding trap, `wait` once, and on interruption poll with `kill -0`
  (not a second `wait` -- confirmed live that a second `wait` on an
  already-once-interrupted pid can simply hang rather than detect the
  child's real later exit) until the group is actually gone, then restore
  the original traps exactly and return the standard 128+signal code
  (129/130/143). Getting there needed working around two genuine bash
  `wait`/trap subtleties beyond the one above, both confirmed live before
  landing on this design: a background (`&`) job in a script inherits
  SIGINT as `SIG_IGN` (POSIX), so a trap installed *inside* it has no
  effect -- irrelevant to the production fix itself (the pipe's stages
  install no traps of their own) but the reason one early test needed
  `env --default-signal=INT,QUIT`; and `wait "$PID"` returns as soon as
  ANY trapped signal reaches the *calling* process, regardless of whether
  `$PID` has actually exited yet.
- **P3 (`omabackup-rev-2`) -- `timeout` without `--kill-after` does not
  actually guarantee the ceiling it exists to guarantee.** Measured live:
  a child that ignores TERM still returned `124`, but only after 20 real
  seconds under a configured 3s limit -- the exit code lied about the
  ceiling having been respected. `--kill-after=5s` added, matching the
  idiom already used everywhere else in this codebase `timeout` is a real
  control (`bin/omabackup-tui`, `test/config.test.sh`,
  `test/log.test.sh`, `test/vm/run.sh`, and `test/vm.test.sh` which
  itself asserts the flag's presence) -- this was the one place it had
  been missing. Honest limit noted in the review and kept in the code
  comment: `--kill-after` closes "ignores/is slow to handle TERM", not a
  stage blocked in kernel I/O wait (state `D`), which cannot be signaled
  at all until its syscall returns.
- **P3 (`omabackup-rev-2`) -- `timeout`'s own distinct `124` was being
  thrown away into a generic, alarming message.** All three call sites
  (`verify_bundle`, `_verify_cache_entry`, `cmd_restore`) collapsed every
  extraction failure -- corrupted artifact, decompression bomb, *or* a
  legitimate restore from slow media that genuinely exceeded the ceiling
  -- into the same `return 1` / "could not extract". Fixed at the
  highest-visibility site: `cmd_restore` now distinguishes `_extract_rc
  == 124` and names `OMABACKUP_RESTORE_TIMEOUT_SEC` directly in the
  message, so a slow-pendrive restore reads as "raise this if the artifact
  is legitimately large" instead of implying corruption. The other two
  call sites (local build/cache self-checks, not user-facing restores in
  the same way) were left generic -- lower priority, not blocked on
  anything.
- Also cleaned up per `omabackup-rev-2`'s review, both nits rather than
  findings: `--` added before both paths in the child pipe
  (`zstd -dc -- "$1"`, `tar -C "$3" ... -- `) as free defense-in-depth
  against a legitimate path starting with `-`, even though no real
  caller can reach that today; and a comment added at the
  `OMABACKUP_RESTORE_MAX_MEMBERS`/`_MAX_DEPTH` validation noting the
  `^[1-9][0-9]*$` regex is load-bearing for a second reason beyond
  numeric sanity -- both values are later passed as `awk -v`, which
  interprets backslash-escape sequences in `-v` values (POSIX/gawk
  behavior), so restricting them to bare digits first also forecloses
  escape-sequence injection through `-v`.
- `omabackup-rev`'s own P3 against the *test* fixtures (not the
  production fix): the slow-FIFO producer test helper fed bytes through
  `read -r -n1 -d '' | printf '%s'`, and a bash variable cannot hold a
  NUL byte -- reproduced live against a real `tar | zstd` stream from
  this repo (1,283 bytes, 14 of them NUL, came out 14 bytes short through
  that loop), meaning the "byte-exact slow source" the tests claimed to
  build was never actually proven byte-exact. Fixed by replacing the
  loop with a shared `_slow_feed_fifo` helper that moves each byte
  through `dd` on an open FD instead of a shell variable, plus a new,
  dedicated regression that feeds a source built from literal bytes
  including several NULs through the helper and asserts the reproduced
  stream is byte- and hash-identical to the source -- proving the
  property the later timeout/signal tests depend on, rather than
  assuming it.

Full suite after this round's fixes: **1250 passed, 0 failed**.

### Round omabackup-29: the round-28 test fixes needed their own review, and had a real gap

Dispatched narrowly, on just the two round-28-response changes above (the
`_slow_feed_fifo` helper and the `awk -v` comment) -- explicitly scoped
to skip re-reviewing the already-reviewed signal-forwarding/`--kill-after`/
rc=124 layer itself. Both reviewers converged on the same gap, from
different angles: `omabackup-rev` (P3) and `omabackup-rev-2` (nit, but
endorsing the same fix) both found `_slow_feed_fifo` never checked its own
`stat`/`exec`/`dd` exit status -- a mid-run `dd` failure would silently
feed fewer bytes than the source, which is the exact shape of defect this
helper exists to close, just relocated one level down. Fixed: each step
now fails fast and closes the FIFO on error instead of continuing past a
silent short feed; the NUL-byte proof test now asserts the feeder's own
exit code is 0 instead of discarding it.

`omabackup-rev-2` additionally verified, independently and exhaustively,
that the fix actually holds: fed all 256 possible byte values (not just
NUL) through the real helper and confirmed an identical hash out; ran the
old `read -r -n1 -d ''` loop side by side against a NUL-containing source
and confirmed it really did fail before this round's fix (a genuine
fail-before/pass-after, not assumed); confirmed `status=none` suppresses
only `dd`'s own summary line, never its error diagnostics or exit code;
and confirmed the `awk -v` comment's claim and scope directly, including
which two of the four overrides are and are not `awk -v`-bound. No
disagreement between the two reviewers, and no findings against the
already-reviewed round-28 layer resurfaced.

Full suite after this round's fix: **1251 passed, 0 failed**.

### Two logging gaps found against a real incident, closed after design consultation

The user hit the exact scenario the persistent-log feature (above) was
supposed to explain: the panel showed `check failed` /
`config: terminal did not report completion; status refreshed`, and
today's log file had no `config` line anywhere. Investigation (Plan Mode)
found two independent gaps:

1. This machine's installed systemd units were stale -- the repo's own
   templates already carry `Environment=OMABACKUP_LOG_SKIP=1`, and
   `cmd_reload` already refreshes installed units from them on every run,
   but this machine had not run `reload` since that fix shipped, so
   `sync`/`push` timer runs were duplicating into the file log
   (~20 routine lines/day, confirmed directly). Operational, not a code
   fix -- addressed by actually running `reload`.
2. Two places in `Panel.qml` detect a real problem without ever hearing
   from a live `bin/omabackup-tui` wrapper, so neither could log anything:
   `externalRecoveryTimer.onTriggered` (no heartbeat for
   `externalRecoveryMs`, default 900s = 30x the wrapper's own 30s
   heartbeat -- **this is exactly the user's incident**), and
   `externalProc.onExited`'s `code !== 0` branch (the terminal launch
   itself failed, so there was never a wrapper process at all).

Design-consulted before writing any code (`herdr-ask`, round
omabackup-12) -- same precedent as the original logging feature itself.
Both reviewers independently converged on `Util.execArgv` (`qs.Commons`)
over `killGroup`'s disposable-`Process`-plus-backstop pattern, for a
reason the initial draft plan didn't have: `killGroup`'s `Process`
requires the *panel itself* to survive long enough to observe `exited`
and call `destroy()`, which cannot be assumed at either site (900s of
already-degraded state at one; a leaked `Qt.createQmlObject` if never
destroyed). `execDetached`'s child is independent of the panel's own
lifecycle. Both reviewers also converged on keeping a `timeout` bound on
the dispatch (since `execDetached` gives no way to observe a hang), with
one reviewer (`omabackup-rev-2`) finding, by reading `lib/log.sh`
directly, that `_log_write` appends its line *before* it ever reaches its
own `flock -x -w 5` -- meaning the initially-proposed matching `5s`
external timeout was only safe by an unwritten internal ordering; raised
to `10s`, with a comment explaining why, to stop depending on that
coincidence.

Also settled by consultation: the outcome field must read `failed
(no heartbeat)` / `failed (launch)`, not free text -- the log's existing
outcomes are `ok`/`failed (exit N)`/`failed (signal X)`/`still failing
(exit N)`, and a human `grep failed`-ing the file after an incident
(confirmed to be the actual use case -- this whole investigation started
because that grep came up empty) needs to catch these two new lines the
same way. And a possible "duplicate" -- the wrapper eventually completing
and logging its own real outcome shortly after the panel already gave up
-- is kept deliberately, not deduplicated: two different true facts
("the panel stopped waiting" vs. "the wrapper finished, and how")
together reveal a slow-not-dead wrapper a single line couldn't
distinguish, linked by a shared `token` in both detail strings.

One review-caught bug fixed before it ever shipped: the launch-failure
site's own guard (`root.cli !== ""`) did not also check `action !== ""`,
unlike the recovery-timer site, which already had that guard structurally
via an early return. Without the fix, a launch failure with an already-
cleared `externalAction` would have logged a line with a blank action
field -- reopening the exact shape of bug already fixed once elsewhere
(round omabackup-23). `errBuffer` (an unbounded `StdioCollector`) is now
truncated to 2000 chars with a marker and stripped of embedded NULs
before becoming an argv element, and the exit code is preserved in the
detail even when stderr is also present (the original draft's
`errBuffer || ("exit " + code)` shape silently dropped the code whenever
stderr was non-empty).

Two new headless QuickShell probes (`test/qml/panel-logs-recovery-timeout.qml`,
`test/qml/panel-logs-launch-failure.qml`), following this suite's own
"hand-maintained mirror" convention -- driving the real handler logic
against a stub `omabackup` CLI that records its own invocation argv to a
file (`Util.execArgv`/`execDetached` gives no completion signal to wait
on, so the probes poll for the file instead of asserting immediately).
Both fail-before/pass-after verified directly: the launch-failure probe's
second scenario (empty `externalAction`) was run against a scratch copy
with the `action !== ""` guard removed and correctly caught the
regression (a second log line with a blank action field appeared) before
being counted as a real regression test. One structural substring check
added alongside them for the one fact a behavioral probe cannot easily
prove without shelling out to `ps` mid-run: that `timeout` really is the
literal prefix `Util.execArgv` is given at both sites, not just present
somewhere in the file.

Full suite: **1254 passed, 0 failed**.

### Round omabackup-30 review of the implementation: a real race and a real architectural bug, both closed

`herdr-review` dispatched on the implementation above. `omabackup-rev`
found two P2s and a P3; `omabackup-rev-2` found one P2 -- the same
underlying fact `omabackup-rev` also flagged from a different angle
(CONFIRMADO), plus independently verified everything else in the diff was
correct.

- **P2 (`omabackup-rev`) -- `externalProc.onExited` re-read mutable root
  state instead of its own launch's captured identity.** The handler read
  `root.externalAction`/`root.externalToken` at CALLBACK time, not the
  values that were actually active when THIS launch started. A late,
  stale exit from session A arriving after root's own state had moved on
  to session B would stop B's recovery, clear B's busy/token, overwrite
  B's `lastError`, and log a failure under B's token that actually
  belonged to A. `canOpenExternalTui`'s own `!busy` gate makes this
  unreachable by any caller in the codebase today, but the fix -- capture
  `launchAction`/`launchToken` on `externalProc` itself when the launch is
  armed, and refuse to act at all in `onExited` unless they still match
  the currently active session -- removes the dependency on that gate
  holding forever, rather than trusting it implicitly. Verified with a
  genuine, deterministic race in the new test probe: session A's
  `externalProc` launched with a real 0.4s delay before its own non-zero
  exit, root's session identity switched to session B 100ms in (while A
  is still running), and the probe confirms A's late exit changes nothing
  about B's state and logs nothing under A's stale identity.
- **P3 (`omabackup-rev`) -- the `timeout` bound did not actually bound
  what it was supposed to.** `Util.execArgv`'s own implementation is
  `Quickshell.execDetached(["bash", "-lc", 'exec "$@"', "bash"].concat(argv))`
  -- passing `timeout` as part of that `argv` (the first draft's own
  shape) puts it INSIDE the login shell, so `timeout`'s own clock starts
  only after `bash -lc` has already finished sourcing the user's profile.
  A hung profile was therefore never bounded at all, despite the
  comment's own claim that it was. Fixed with a small shared
  `logEventDetached(argv)` helper that calls `Quickshell.execDetached`
  directly, with `timeout` as the true outermost element wrapping the
  whole login-shell invocation -- still injection-safe (every value stays
  a literal argv element through `"$@"`, the `bash -lc` string itself
  unchanged and constant).
- **P2 (both reviewers independently, converging on the same fact) -- a
  permanent comment asserted a correlation mechanism that did not exist.**
  The comment justifying the decision not to deduplicate the panel's two
  log lines per session claimed the wrapper's own `_on_exit` log-event
  calls already carried the session token -- they did not.
  `bin/omabackup-tui:190,192` fixed to include `(token $token)` in both
  calls, closing the gap the comment had assumed was already closed.
- **P2 (`omabackup-rev`) -- the two new QML probes did not actually
  exercise the properties they claimed to.** The original probes'
  launch-failure scenario used short ASCII stderr and only tested the
  empty-action case, never actually exercising truncation, NUL-stripping,
  or the (then-nonexistent) stale-identity guard. Rewritten into five
  sequenced scenarios: normal failure, the real stale-substitution race
  above, empty-action, NUL-stripping in isolation (a short
  `"BEFORE\0MORE"` blob -- proving the two halves survive JOINED, which a
  Qt/QProcess-level truncation-at-NUL upstream of this code could not
  produce), and truncation in isolation (2500 pure-ASCII characters, no
  NUL at all -- proving the >2000-char cut on its own, not conflated with
  NUL-handling in the same oversized blob the way the first draft's single
  combined scenario had been, which could not actually distinguish the two
  properties from each other). A new bash-level regression
  (`test/panel.test.sh`) captures `bin/omabackup-tui`'s own real invocation
  argv and confirms the token fix above. Structural substring checks
  (`test/panel.test.sh`) extended to anchor on `logEventDetached` itself
  and the launch-identity guard's own field names, not just the `timeout`
  prefix as before -- per `omabackup-rev-2`'s own suggestion, turning "a
  mirror that can silently drift" into "a mirror that breaks the suite
  when it drifts."
- **P3 (`omabackup-rev`) -- both probes leaked a `/tmp` directory per run,
  outside `test/run.sh`'s own `TMPDIR` scoping.** Fixed with
  `Quickshell.env("TMPDIR")` (the same access pattern this shell's own
  `shell.qml`/`Color.qml` already use for `HOME`), falling back to `/tmp`
  only if unset.

One self-inflicted bug found and fixed before it ever reached review: an
intended `\x00` escape sequence in one of the two probe files was
transcribed as an actual, literal NUL byte during authoring -- caught by
directly inspecting the file's raw bytes (`python3 -c "...count(b'\x00')..."`)
after `grep`/the Edit tool's own string-matching started failing
inexplicably against text that LOOKED identical when read back. Fixed by
rewriting the byte in place with Python, not by retyping the surrounding
QML by hand a second time.

Full suite after this round's fixes: **1257 passed, 0 failed**.

### Round omabackup-31: a follow-up review of round-30's own fixes, and it earned its keep

`herdr-review` dispatched narrowly on round-30's own fix set (the four
items above). `omabackup-rev` found one real P2 and two P3s;
`omabackup-rev-2` independently verified the four fixes were each correct
on their own merits (including measuring the `timeout` fix's real effect
with a fabricated slow login profile: without it, `rc=0` after the full
3s a hung profile took; with it, `rc=124` at the configured 1s bound) and
found two P3s of its own, one of which converges with `omabackup-rev`'s
own P3 on the exact same underlying gap.

- **P2 (`omabackup-rev`) -- the two new QML probes' assertions about
  sanitization, truncation, and guard-ordering only proved their own
  private mirror copies of the logic were correct, never that the REAL
  `Panel.qml` matched.** Reproduced directly: removing the NUL-strip or
  the 2000-char truncation from `Panel.qml`, or moving the stale-callback
  guard to run AFTER the state mutations it exists to prevent, would leave
  every existing check green. This is the same "hand-maintained mirror,
  not import" tradeoff this whole test suite already accepts elsewhere
  (documented in `killGroup`'s own comment) -- not something to solve with
  a full module-extraction refactor in this round, but the SPECIFIC gap
  (nothing anchored these exact expressions, or their order, against the
  real source) is closeable cheaply. Three new structural substring checks
  added in `test/panel.test.sh`, anchored directly on `Panel.qml`'s own
  text: the NUL-strip and 2000-char truncation literals, and an
  ORDER-sensitive pattern (`*guardText*'root.externalAction = ""'*`,
  bash's `*A*B*` glob requiring A before B) proving the guard's own text
  appears before the first state mutation it's supposed to gate.
- **P3 (both reviewers, converging on the same gap from different
  angles) -- the timeout structural check itself would have passed a
  reordered, still-broken version of the fix.** Two independent `&&`-ed
  substring clauses impose no order between them --
  `omabackup-rev-2` constructed the exact regression
  (`["bash", "-lc", 'exec "$@"', "bash", "timeout", ...]` -- `timeout`
  moved back inside the login shell, just written by hand instead of
  through `Util.execArgv`) and confirmed the OLD two-clause check passed
  it. Fixed with a single ordered pattern instead of two independent
  ones, the same `*A*B*` technique as the guard-ordering fix above --
  named by `omabackup-rev-2` as the same family of defect this project
  already took seriously in rounds 15 and 18 (an assertion that stops
  discriminating in silence).
- **P3 (`omabackup-rev`) -- the token-correlation regression only covered
  the wrapper's normal-exit path, never its signal path.**
  `bin/omabackup-tui`'s `_on_exit` has two nearly-identical `log-event`
  calls (`"exit=$rc"` and `"signal=$TUI_SIGNAL"`); the earlier fix's own
  test only drove the first. A same-shaped bug in the second could have
  hidden indefinitely. The existing HUP-signal fixture (already present
  for an unrelated regression) now also records its own `log-event` argv
  and asserts the token there too.
- **P3 (`omabackup-rev-2`) -- phase 3's "nothing was logged" assertion in
  the launch-failure probe used a fixed ~800ms window, not a real
  completion signal, and could pass for the wrong reason (the write just
  hadn't landed yet) rather than because it was genuinely suppressed --
  precisely the same login-shell-profile latency the round's own `timeout`
  fix exists to bound, not eliminate.** Fixed using the standard technique
  for proving a negative in an async system: after the suppressed
  attempt's own process has actually exited (`!externalProc.running`, a
  real signal, not a guess), dispatch a second, KNOWN-VALID sentinel
  `log-event` call and wait for IT to land with the same retry loop
  phase 1 already uses; only the content BEFORE the sentinel in the
  record file is what the suppressed attempt could possibly have
  contributed. The same "wait for the real signal, not a guessed window"
  fix was applied to phase 2's own completion check for the same reason
  (`omabackup-rev`'s related point that a fixed tick count there could
  also check before the exit was actually delivered), and phase 2's own
  artificial delay was widened (0.4s -> 0.8s) for a wider safety margin
  against a starved event loop -- `omabackup-rev-2`'s own assessment that
  a flake there fails in the safe direction (a spurious red, not a false
  green) made this a lower-priority hardening, not a required fix, but
  cheap enough to do anyway.

Full suite after this round's fixes: **1259 passed, 0 failed**.

### Round omabackup-32: the second correction-round's own verification, and where this stopped

`herdr-review` dispatched on round-31's own fixes -- the second and, per
this project's own "max 2 correction rounds" discipline, LAST
self-directed correction-verification round before any remaining finding
goes to the user instead of being fixed unilaterally. This round produced
a genuine, and instructive, split: `omabackup-rev` reported two more P2s
and three P3s; `omabackup-rev-2` explicitly **APPROVE**d, stating plainly
that no unresolved P1 or P2 remained, and characterized the overlapping
concern as low-priority residue for "a future round, or never."

Three of `omabackup-rev`'s findings were precise, cheap, and clearly
worth fixing regardless of the disagreement -- applied immediately, not
treated as requiring a fresh round:

- The `launchAction`/`launchToken` guard-ordering anchor only ordered
  `launchAction`'s own comparison against the mutation, leaving
  `launchToken`'s comparison free to move after `root.externalAction = ""`
  without breaking the check -- a real, narrower regression shape than
  "the whole guard moved" (which `omabackup-rev-2`'s own testing HAD
  caught). Fixed by anchoring both comparisons as one unit, ending at the
  guard's own `) return`.
- The truncation anchor only required `errText.length > 2000` to appear,
  not the assignment `errText = errText.slice(0, 2000)` -- a no-op body
  would have still passed. Fixed by anchoring the full `if (...) errText =
  ...` line as one literal.
- The `timeout`-wrapping anchor's ordered `*A*B*` pattern still accepted
  `Util.execArgv(["timeout", ...])` -- "timeout text before bash -lc text"
  is also true for that construction, which puts `Util`'s own internal
  login shell back outside `timeout`'s reach (the exact round-30 defect,
  surviving through the ordered check that was supposed to close it).
  Fixed by anchoring the literal call shape
  `Quickshell.execDetached(["timeout"` instead.

All three fixes verified fail-before/pass-after against the exact
regressions described, applied to a scratch copy of `Panel.qml` (not the
real file) via Python string replacement, confirming each check now
rejects what it previously accepted.

Two comment corrections from `omabackup-rev-2`, also applied: a stale
"0.4s" reference in `panel-logs-launch-failure.qml` left over from
widening phase 2's delay to 0.8s; and, more substantively, the
phase-3 sentinel's own comment was rewritten after `omabackup-rev-2`
pointed out it attributed the proof of absence to the wrong clause --
`beforeSentinel` is a readability aid, not what actually closes the case;
`lines.length === 11` is, since it catches a leak wherever in the file it
lands, not only before the sentinel. `omabackup-rev-2` flagged the
mis-attribution as more urgent than the underlying gap itself, since a
future reader could "simplify" the check down to just the misleadingly
central-looking `beforeSentinel` clause and silently remove the part that
actually works.

**What was NOT fixed, and why this is where self-directed correction
stops:** `omabackup-rev`'s remaining findings -- that the phase-3 sentinel
does not FORMALLY fence the suppressed attempt's own write (both are
independent `execDetached` chains with no ordering guarantee, so a
sufficiently delayed leak could in principle land after the sentinel and
still pass), and that phases 2/4/5 still read their target state after a
real-but-not-fully-synchronized signal rather than a true blocking
handshake -- are real, and `omabackup-rev-2` independently confirmed the
same underlying facts. The two reviewers diverge only on severity:
`omabackup-rev` weighs the sentinel gap as P2 and recommends a
synchronous in-memory dispatch log or an explicit join before proving
absence; `omabackup-rev-2`, having derived that the check's REAL
soundness rests on `lines.length` catching a leak anywhere in the file
(not on the sentinel ordering the way its comment used to imply), assesses
the residual window as narrow enough (it requires a reintroduced bug's own
leaked write to lose a race against another near-identical, independently
dispatched write) to defer indefinitely without blocking. This is a
genuine severity disagreement over the same underlying facts, arriving
exactly at the point this project's own review discipline says to stop
iterating and hand the state to the user rather than picking a side
unilaterally.

Full suite after this round's fixes: **1259 passed, 0 failed**. Both
`herdr-review` rounds' full test-suite runs (`omabackup-rev-2`,
independently) matched.

### Reading the log back: a Settings TUI item, and a panel section

The persistent log (above) only ever had a write side. The user asked for
two consumers of the same log files, in the same message that also
reported two live bugs handled separately (a one-off dimmed-but-clickable
Settings button, not reproduced; the enable/disable toggle not responding
on one 34" ultrawide monitor specifically, not the other two -- a
hardware/compositor question still being triaged, not a code change).
Before building the panel side, the user picked a design from three ASCII
mockups (an inline status-line caption, an expandable footer section, and
a hover-tooltip indicator) -- the expandable section, matching "Current
settings" exactly.

One shared read primitive, `_log_tail(n)` (`lib/log.sh`), walks day-files
newest-first and pulls only as many lines from each as still needed --
found and fixed a real bash pitfall while writing it: `local n="$1"
remaining="$n"` in ONE statement leaves `remaining` empty, since bash does
not see a variable just assigned earlier in the same `local` line when
expanding a later one on that line (confirmed live in isolation); splitting
into two `local` statements fixed it.

Two consumers:
- `omabackup log-tail [N]` (default 20) -- a new, documented (unlike
  `log-event`/`kill-group`) CLI subcommand, used by the Settings TUI's new
  option 8 ("View log"): prompts for a line count, prints the real content
  directly (not via the one-line `notice` mechanism, since `tui_header`'s
  own screen-clear at the top of the next loop iteration would erase
  multi-line output before it could be read), and waits for an explicit
  keypress before returning to the menu. `tui_header` itself (shared by
  both `config` and `restore`) now also prints the log's own directory,
  tilde-shortened -- the user's second, smaller ask in the same message.
- `cmd_status --json` gains a `recentLog` field (fixed at 5 lines, not
  configurable -- a glance, not a viewer), reusing the exact round-trip the
  panel already makes on every refresh instead of a second Process/onExited
  block. `Panel.qml`'s "Recent activity" section mirrors "Current
  settings" exactly (same collapsed-by-default Item+header+"+"/"-"+
  MouseArea shape, same `settingsRevealTimer` reused rather than
  duplicated), with a flat `Repeater` over `statusDoc.recentLog` (the
  Verification alerts list's own shape, not "Current settings"'s 2-column
  Grid -- log lines are not key/value pairs) instead. `applyStatus`'s
  existing document-shape validation gained one more required field
  (`Array.isArray(parsed.recentLog)`), matching how `destinations`/
  `scheduler` are already required, so a malformed or missing field cannot
  reach the Repeater and throw at render time.

A real, self-inflicted bug caught before it shipped: `log-tail` fell
through `_log_policy_for_cmd`'s default `failure` policy (nothing in that
case statement named it), so running it successfully wrote its OWN
"log-tail ok" line into the very log it was just asked to display -- a
read that mutates what it reads. Fixed by adding it to the same `never`
bucket as `log-event`/`kill-group`/`version`/`artifacts`/`help`. Caught by
a regression that runs it twice and asserts the log is unchanged, not by
inspection.

Adding an 8th Settings TUI option broke three existing tests that had
baked in the *previous* boundary of the menu: two asserted the exact
`"Please choose 1-7 or q."` text (now `1-8`), and one used `8` itself as
an example of an out-of-range choice -- which stopped being true the
moment 8 became a real option, and was changed to `9`. Caught by the full
suite, not anticipated in advance.

Full suite: **1280 passed, 0 failed**.

### Round omabackup-33 review: five real bugs, one of them already shipped and never caught

`herdr-review` dispatched on the log-viewing feature above. `omabackup-rev`
found five P2s and three P3s; `omabackup-rev-2` independently found one P2
of its own (the most consequential finding of the round) and confirmed
everything else in the diff.

- **P2 (`omabackup-rev-2`) -- the SAME bash `local`-chaining pitfall
  `_log_tail` had, already shipped and never caught, in `_into_cleanup`
  (`bin/omabackup`).** A repo-wide scan (38 shell files) for `local a=1
  b=$a`-shaped statements found one real occurrence outside this diff:
  `local into="$1" boundary="$2" d="$into"` left `d` empty, so the
  cleanup loop's own `-n "$d"` was false immediately and the function has
  been a complete no-op since it was written -- across all 17 call sites
  in `cmd_restore`'s error paths, with zero prior test coverage. Fixed
  with the same two-`local`-statement split, and two new tests (a real
  no-op-if-broken directory tree that actually gets cleaned up to the
  boundary, and a non-empty ancestor correctly stopping the climb) --
  extracting the real function from `bin/omabackup`, not a hand-copy.
- **P2 (`omabackup-rev`) -- `_log_tail` broke on a `LOG_DIR` containing a
  space.** `for f in $(command ls ... | sort -r)` word-splits the
  result; `OMABACKUP_LOG_DIR`/`OMABACKUP_STATE` are both user-settable,
  so this was reachable. Fixed with a native bash glob into an array
  instead of parsing `ls` output.
- **P2 (`omabackup-rev`) -- `log-tail` still required the group
  manifest.** The central gate (right before the main dispatch case)
  only exempted `log-event`/`kill-group`; `log-tail` fell through it, so
  exactly a broken install (a missing/moved manifest) could not use the
  one command meant to help explain it. Added to the same exemption.
- **P2 (`omabackup-rev`) -- N validation accepted a decimal too large for
  bash's signed 64-bit arithmetic.** `^[1-9][0-9]*$` alone let a value
  above `INT64_MAX` through, which then wrapped to a large NEGATIVE
  number inside `(( remaining <= 0 ))`, returning SUCCESS with zero
  lines -- silently wrong, not rejected. Fixed with the same
  length-then-range check `_log_retention_normalize` already established,
  against a new `LOG_TAIL_MAX_LINES=100000` ceiling.
- **P2 (`omabackup-rev`) -- `tui_header`'s new log-path line was not
  sanitized.** `LOG_DIR` is derived from user-settable environment
  values, and `_tilde` is a plain string substitution -- a crafted value
  with a CSI sequence or an embedded newline could clear the screen or
  forge an extra banner line. Piped through `tui_sanitize_field`, the
  same function `_log_write` already trusts to make a log LINE safe.
- **P2 (both reviewers, converging) -- making `recentLog` a REQUIRED
  field in `applyStatus` turned an additive change into a breaking one.**
  `resolveProc` prefers any `omabackup` already on PATH over this
  checkout's own binary; an updated panel talking to an older CLI still
  on PATH would emit a v1 document with no `recentLog` key, and requiring
  it rejected the WHOLE document -- destinations, scheduler, config, all
  of it -- over one 5-line cosmetic field. Fixed per both reviewers'
  identical suggested fix: absence now means `[]` (already its documented
  meaning), and only a PRESENT-but-wrong-shape value is still rejected.
- **P3s (`omabackup-rev`), all test-quality, all fixed:** the "capped at
  5" test used only 3 events and substring containment, which would have
  passed against a wrong cap OR wrong order -- rewritten with 6 distinct
  events and an exact ordered-array comparison. The "Press Enter to
  continue" PTY test sent all keystrokes upfront and only checked the
  prompt text appeared somewhere -- rewritten with a synchronized,
  wait-then-send FIFO driver that proves the redraw is blocked until the
  continuing keystroke (and, while building it, caught a real bug in the
  new driver itself: waiting for "Choose an option" to reappear returned
  instantly, since that string already existed from the first menu draw
  -- fixed with an occurrence-counting wait, the same shape
  `restore.test.sh`'s own `_restore_tui_wait_count` already uses). A test
  used a predictable shared `/tmp/tail_empty_out` path, risking collision
  with a concurrent suite run -- moved under its own `mktemp -d`.

Every fix verified fail-before/pass-after against the exact regression
described, several by temporarily swapping in a mutated copy of the real
file and restoring it afterward (confirmed via `git diff` showing no
stray changes each time).

Full suite: **1292 passed, 0 failed**.

### Round omabackup-34: a measured second review, and a wrong suggested fix caught before it shipped

`herdr-review` dispatched on round-33's own fixes. `omabackup-rev` found
five more P2s and three P3s; `omabackup-rev-2`'s tone shifted noticeably
from round 33 -- confirming six of the fixes by direct measurement,
finding only two P3s of its own (both latent, neither live), and
explicitly declining to escalate `omabackup-rev`'s largest finding (see
below) to blocking. This round's own fixes are correction round 2 for
this feature's review cycle -- the last self-directed round before any
further finding goes to the user rather than being fixed here.

**A wrong suggested fix, caught before landing it:** `omabackup-rev`
proposed `local -` to scope `nullglob`'s mutation to the function, the
same shape already used for trap save/restore elsewhere in this project.
Tested directly before trusting it: `local -` only scopes `set -o`
options (the ones in `$-`), never `shopt`-managed ones like `nullglob` --
confirmed live (`local -; shopt -s nullglob` inside a function still
leaks `nullglob=on` to the caller after return). Fixed instead with the
actual established idiom for this (`lib/tui.sh`'s own `trap -p`/restore
pattern, applied here as `shopt -p nullglob` saved and `eval`'d back).

Six fixes landed:
- **`_log_tail`'s sort was still newline-delimited.** The array-glob fix
  (round 33) closed spaces; a LOG_DIR containing an embedded newline would
  still split one path into two lines through `printf '%s\n' | sort`.
  `omabackup-rev-2` independently confirmed this was a PRE-EXISTING
  limitation the old `ls`-based version already had too (fails closed --
  shows nothing -- not a live regression this round introduced). Fixed
  with a NUL-delimited sort (`sort -z`, `mapfile -d ''`) regardless, and a
  new test with a real embedded newline in the state path.
- **A read failure was silently reported as "nothing logged."** `tail`'s
  own exit status was never checked; an unreadable-but-existing day-file
  (wrong permissions, or any other real I/O failure) produced the same
  empty result as a legitimately empty log. Fixed by checking `tail`'s
  status, re-confirming with a second `[[ -f ]]` so the one case that must
  stay benign -- the file racing away between the loop's own check and the
  `tail` call, via this project's own pruning under its own lock -- still
  behaves like "this file had nothing," while a genuine read failure now
  aborts with a clear, actionable message from `cmd_log_tail`.
- **`nullglob`'s mutation leaked to the caller.** See above; fixed with
  save/restore via `shopt -p`, not `local -`.
- **`log-tail` silently ignored extra positional arguments.** `log-tail 2
  typo` used to succeed printing 2 lines; now rejected with a usage
  message, matching every other real subcommand's own exact-argument-count
  discipline.
- **The synchronized PTY test's one remaining absence check was still a
  fixed-window guess** (`sleep 0.2`, the exact same class of fragility
  already fixed once for the launch-failure QML probe's phase 3, round
  omabackup-31) -- `omabackup-rev-2` measured that a broken-gate redraw
  routes through a real subprocess spawn (`tui_header` plus `$cli config
  show`) and can exceed 200ms on a loaded CI machine, which would pass the
  test with the bug present. Redesigned around `omabackup-rev`'s own
  suggested technique instead of trying to pick a better number: send `q`
  itself as the continuing keystroke. `tui_read_line` accepts any line, so
  a WORKING gate consumes it as "continue" and the process survives to a
  redrawn menu (needing a second `q` to actually exit); a BROKEN gate lets
  that same `q` fall straight through to the outer menu's own cancel
  branch, and the whole process exits after just the one keystroke. The
  observable becomes "is the process still alive", not a timing window --
  no sleep, no guess. The driver itself was also hardened to match
  `restore.test.sh`'s own established shape (a `driver_failed` flag,
  SIGPIPE-isolated writes, a bounded poll-then-wait instead of an
  unbounded `wait` that a stuck child could hang the whole suite on).
- **Two tests were added for completeness, not defects**: `into ==
  boundary` for `_into_cleanup` (the directory already existed before the
  restore -- the function's own comment already documents this as a
  no-op, and it is the most common real call shape), and the excess-
  positional-argument rejection above.

**Deliberately NOT absorbed into this round, flagged for the user
instead:** `omabackup-rev`'s largest finding was that `_into_cleanup`'s
round-33 fix, while correct for what it does, still is not CALLED from
several real `cmd_restore` paths -- the `--json` preview path, and
several apply-setup failures (state/base/backup/quar directory creation)
that `die` before the fixed function is ever reached. A second, narrower
part of the same finding: if `mkdir -p "$into"` itself only partially
succeeds (creates some ancestors but not the final leaf), `_into_cleanup`
starts its climb at the wrong point and would need to know which
components were actually created, not just where `$into` and `$boundary`
are. `omabackup-rev-2`, reviewing the same fix, confirmed it correct for
what it addresses and did not escalate this to a blocking finding. This
is a real gap, but a different, larger one than "the local-chaining bug
made the function inert" (round 33's actual finding) -- auditing and
extending cleanup coverage across `cmd_restore`'s many failure paths is
closer to a small project of its own than a fix to land inside this
review cycle, and is recorded here as a follow-up rather than attempted
under this round's own scope.

Full suite: **1298 passed, 0 failed**.

### Round omabackup-35: `omabackup-rev-2` APPROVEs outright; a genuine second correction to a round-34 review suggestion; the point where self-directed correction stops

`herdr-review` dispatched on round-34's own fixes -- this project's own
"max 2 correction rounds" discipline was already at its limit going in
(round 33 = initial review, round 34's fixes = correction 1, round 35 is
the review of correction 2). `omabackup-rev-2` gave an explicit
**APPROVE**, stating plainly that nothing in what this round changed
reached P1/P2, and independently verified all four mechanisms this
round's own review questions asked about by direct measurement.
`omabackup-rev` found three more P2s and two P3s.

**A second wrong suggestion caught, this time rev-2's own from round 34:**
rev-2 had proposed `local -` for the nullglob fix; rev-2 tested it again
this round, confirmed it was wrong for exactly the reason already found
(scopes `set -o` flags, never `shopt`), and said so plainly rather than
defending it -- "Estava errada, e confirmei isso eu mesmo aqui."

**Genuine disagreement between the two reviewers, on one point:**
`omabackup-rev`'s P3 argues the redesigned "send `q`, check liveness" PTY
proof (round 34) has a sampling race -- a broken gate's own redraw could
theoretically be observed as "menu redrawn, process still alive" in the
narrow window between the redraw printing and the queued `q` actually
being consumed, misclassifying it as the working-gate outcome.
`omabackup-rev-2` explicitly verified the mechanism's soundness (the
FIFO stays open throughout the observation, `tui_read_line`'s real call
site never inspects its own input) and found no such window. Both are
reasoning about the same code from different angles and neither has
obviously the wrong premise -- this is exactly the kind of narrow,
disputed-severity point this project's own review discipline says to
surface rather than resolve unilaterally, especially now that the
self-directed round budget is spent.

**Applied now, cheap and undisputed:**
- `cmd_log_tail`'s new "could not read" error message interpolated
  `LOG_DIR` raw -- the header's own equivalent line was sanitized in
  round 33, but this direct CLI error path was missed. Piped through
  `tui_sanitize_field`, closing the same gap in the one place it was
  still open.
- A permanent regression for the nullglob save/restore fix itself
  (round 34) -- the manual verification that motivated the fix was real,
  but every existing `_log_tail` test happens to call it with nullglob
  already at its bash default (off), which the ORIGINAL buggy version
  also left off -- so none of the existing tests would have caught the
  bug either. New test covers both starting states, plus the return-1
  (read failure) path.
- A comment documenting that `cmd_log_tail`'s own N validation
  deliberately duplicates `_log_tail`'s internal one (`omabackup-rev-2`'s
  own nit: worth a line so nobody "simplifies" one away later).

**NOT applied, left for the user to weigh rather than treated as this
round's own call:**
- **`_log_tail` still discards `sort`/`wc`'s own exit status.**
  `mapfile < <(pipe)` reports `mapfile`'s own status, not the producer
  pipeline's; a failed `wc -l` reads as an empty string, which arithmetic
  context treats as 0, so `remaining` could stop decreasing and let one
  day-file contribute far more than its fair share of the N-line budget.
  Real, but requires restructuring (dropping the external `sort`
  entirely, or capturing its status some other way) rather than a small
  patch.
- **`cmd_status --json`'s `recentLog` masks a genuine read failure as
  `[]`, same as "nothing logged yet."** This is arguably consistent with
  the ALREADY-decided round-33/34 principle that `recentLog` must never
  be able to break the whole status document (both reviewers converged on
  exactly that for the Panel.qml compatibility fix) -- but it does mean
  the distinction between "empty" and "couldn't read" is lost specifically
  in this one JSON field, which is the case `omabackup-rev` is pointing
  at. Whether that's an acceptable, already-implied tradeoff or a gap
  worth a dedicated fix is a judgment call, not a clear-cut bug.
- **The PTY test's disputed sampling race**, described above.

Full suite: **1301 passed, 0 failed**.

### A third correction round, explicitly authorized by the user past this project's own 2-round default

The three items round 35 left for the user (`_log_tail`'s discarded
`sort`/`wc` status, `recentLog`'s masked read failure, and the disputed
PTY sampling race) were presented with a choice: accept as-is and finish,
or spend one more round fixing all three. The user chose the second
option explicitly, so this round is not a self-directed extension of the
budget -- it is done on direct instruction.

- **`_log_tail`'s `sort`/`wc` status.** `sort` runs inside a process
  substitution feeding `mapfile` (needed so the populated array survives
  outside a throwaway subshell), which means its own exit status is not
  directly exposed the way a literal pipe's `PIPESTATUS` would be.
  Verified instead of assumed: `sort` only ever reorders `files`, never
  adds or drops an element, so comparing `${#sorted[@]}` against
  `${#files[@]}` afterward is a direct, sufficient check -- no exit-status
  plumbing through the substitution needed. `wc -l`'s own status is
  checked directly (it is the last stage of its own inner pipe, so `$?`
  right after the substitution already reflects it correctly), plus a
  format check on its output before trusting it in arithmetic. Two new
  tests stub each command to fail outright and confirm `_log_tail` returns
  1 with no partial output, rather than silently under- or over-counting.
- **`recentLog`'s masked read failure.** `cmd_status`'s own
  `recentlog_json="$(_log_tail 5 | jq ...)"` runs under this script's
  global `set -o pipefail` (line 9), so `_log_tail`'s own failure DOES
  reach `$?` right after the assignment -- nothing previously read it.
  Now captured explicitly into a new `recentLogError` boolean, added
  alongside the existing `recentLog` field. `recentLog` itself still stays
  `[]` on failure -- the round-33/34 principle holds, this field must
  never break the whole document -- but the failure is no longer silently
  indistinguishable from "nothing logged yet." Panel.qml's `applyStatus`
  treats the new field the same optional-but-typed way as `recentLog`
  itself (absent -> `false`, for older-CLI skew; present-but-wrong-type ->
  reject the whole document), and the "Recent activity" section now shows
  "Could not read the log." instead of "Nothing logged yet." when the flag
  is set. New QML probe phase and a bash-level `status --json` test with a
  real unreadable day-file cover both sides.
- **The PTY test's disputed sampling race**, resolved by redesigning
  around the technique `omabackup-rev` itself suggested rather than by
  picking a side: send `x\nq\n` as the continuing input instead of a bare
  `q`. With a working gate, `x` is consumed as "press enter to continue"
  (any input accepted, nothing inspected) and `q` becomes the first real
  menu choice -- 2 menu draws total before a clean exit. With a broken
  gate, the flow falls straight through to the menu, `x` lands there as an
  INVALID choice (forcing an extra "Please choose 1-8 or q." redraw)
  before `q` is finally read as the exit choice -- 3 draws total. Both
  keystrokes are queued up front; the test waits for the process to fully
  and unambiguously exit before counting draws at all, closing the exact
  sampling window `omabackup-rev` raised, rather than checking liveness
  mid-flight. Verified directly against the regressed (gate-removed) code:
  the failure reads `draws=3`, exactly the predicted broken-gate count,
  not merely "some other number" -- proving the technique discriminates
  the two cases for the reason claimed, not by accident.

Full suite: **1306 passed, 0 failed**.

### Round omabackup-36: the review of the user-authorized third round, and where this genuinely closes

`herdr-review` dispatched on round-35's own fixes. `omabackup-rev` found
one real P2 and one real P3, both fixed. `omabackup-rev-2` gave an
explicit **APPROVE**, stated plainly "eu considero genuinamente
concluído," and independently verified all four of this round's own
review questions -- including two things `omabackup-rev` itself flagged
as untested (`recentLogError`'s propagation through `sort`/`wc` failures
specifically, not just the one unreadable-file case that had a real
test).

- **P2 (`omabackup-rev`) -- the array-length comparison for `sort`
  (round 35's own fix) was not a complete substitute for its real exit
  status.** A `sort` that emits every record correctly and only THEN
  exits non-zero satisfies the length check while still being a real
  failure -- `omabackup-rev`'s own suggested test (a stub `sort` that
  `cat`s its input before `exit 1`) reproduced this exactly, sailing past
  the round-35 check. Fixed by dropping the process substitution
  entirely: `sort`'s output now goes to a real temp file, whose write
  directly exposes `sort`'s own exit status (as the last stage of a real
  pipe redirected to a file, checkable regardless of `pipefail`), and
  `mapfile` reads that already-verified file via plain redirection --
  no subshell involved, so the original "mapfile as the last stage of a
  literal pipe loses its own variable" concern that motivated the process
  substitution in the first place does not apply to a file redirect
  either. New test uses the exact pass-through-then-fail stub.
  `omabackup-rev-2`, reviewing the SAME pre-fix code from a different
  angle, measured the residual gap as doubly benign (a `sort` that lies
  about its own status after doing correct work costs nothing to ignore;
  a `sort` that emitted CORRUPTED same-length paths would not survive the
  loop's own `[[ -f ]]` check either way) and did not treat it as
  blocking -- the fix landed anyway, going beyond what either reviewer
  strictly required.
- **P3 (`omabackup-rev`) -- no permanent regression for `status --json`'s
  `recentLogError` against a real unreadable day-file.** Round 35 added a
  QML probe phase that manually injects `{ recentLog: [], recentLogError:
  true }` into a fixture `statusDoc` -- proving the PANEL renders the
  flag correctly, never that `cmd_status --json` itself actually SETS it.
  A genuine `chmod 000` day-file, driven through the real CLI end to end,
  now covers this directly, alongside asserting the rest of the document
  (`schemaVersion`, `destinations`) stays well-formed around it.
  `omabackup-rev-2` independently exercised the two paths this new test
  still didn't cover (a failing `sort` and a failing `wc`, each via a
  PATH-shadowing stub around the real `cmd_status --json` call) and
  confirmed both propagate correctly too.
- **One cheap nit applied** (`omabackup-rev-2`): a comment on the PTY
  test's own log fixture noting that its draw-counting mechanism is a
  plain substring count over the whole transcript, so the fixture content
  must stay free of the literal menu text "Choose an option" -- not
  discovered by whoever next makes the fixture "more realistic."
- **Not applied, explicitly deferred as a future simplification, not a
  defect:** `omabackup-rev-2`'s own observation that day-files sorted by
  name already come back in order from bash's OWN glob expansion (the
  filenames are `omabackup-YYYY-MM-DD.log`), so the external `sort`
  process could be eliminated entirely in favor of a plain bash reverse
  iteration -- less code, no `PATH` dependency, no exit-status question
  to answer at all. Correct and worth doing next time this function is
  touched for another reason; not retrofitted into this already-landed
  fix.

Both reviewers converged on the same conclusion this round, from
different directions: nothing left is a behavior defect, only
method-quality nits on already-correct code, and continuing to iterate
past this point would be diminishing returns. The one item both
explicitly agree is genuinely still open -- `_into_cleanup`'s call-site
coverage across `cmd_restore` -- remains recorded as its own follow-up,
not something either round tried to fold in.

Full suite: **1314 passed, 0 failed**.

### Two panel-copy fixes from a real screenshot, and a real multi-monitor architecture bug found and deliberately not fixed yet — 2026-09-01

The user reported a screenshot of the live panel: text felt "out of
alignment," one line ("GitHub sent 11h ago") seemed to be pushing content
down, another line ("7 checks passed. The backup covers every file the
system reads right now.") "no longer made sense," and separately, across
their real 3-monitor Hyprland setup (49"/27"/34"), enabling OmaBackup from
one monitor's bar left the other monitors' panels showing it disabled —
both the toggle state and the bar icon disagreeing across monitors. The
user's own hunch was "isso está me cherando problema no waybar."

**GitHub-sent line: removed, per the user's own choice.** Asked whether the
layout complaint was a real positioning bug or just redundant/cluttered
content; the user picked the latter (`É só redundante/poluído (remover a
linha)`). Removed the `Text` block that duplicated the GitHub button's own
tooltip (`sent Xh ago` / `never sent` / the failure message). One tradeoff
worth recording, not raised with the user since it was not what they asked
about: that line's own comment explained it existed specifically for
keyboard-only users, since `qs.Ui.Button`'s tooltip only shows on
`mouseArea.containsMouse`, never on keyboard focus. Removing it removes
that affordance; nothing currently replaces it. Worth a look if a
keyboard-navigation pass on the panel ever happens.

**"N checks passed..." line: root cause found, then removed, per the
user's own choice.** `passCount` (`Panel.qml`) counted `report.counts.pass`
-- every `finding pass` the CLI's `verify` emits. That set was not stable:
`git log -S` shows the sentence itself was written in `3c705d5` (05:28 on
2026-08-24), while `probe_scheduled` and `probe_stale` (`bin/omabackup`)
were both added later the *same day* (`ed08571` at 16:12, `ebd4bed` at
17:47) and both contribute their own `pass` findings ("scheduled: the
backup runs unattended," "last successful backup Xm ago") into the same
count the sentence quotes. The sentence's claim -- "the backup covers
every file the system reads right now" -- was accurate when every passing
check was a coverage probe (hypr-lua, shell-json, plugins, migrations,
packages, link-integrity); it stopped being accurate once two unrelated,
non-coverage checks started contributing to the same N. This is what the
user meant by "não faz mais sentido": not a subjective wording gripe, a
sentence that quietly stopped being true as the set of things it counts
grew. Presented three options (split coverage from operational counts and
keep the sentence; reword to not overclaim; remove the sentence entirely,
since the panel's own top summary line already says `covered · last
backup Xh ago · N groups · N files`, and the new "Recent activity" section
now gives a real detail view). The user chose removal. The now-unused
`passCount` property was removed alongside it, not left as dead code.

Both removals: no test referenced either removed string or the
`passCount` property (checked directly before editing), so no test
changes were needed. Full suite after: **1314 passed, 0 failed**.

**Multi-monitor `IpcHandler` collision: a real, confirmed architectural
bug, deliberately NOT fixed this round.** Investigating the third,
per-monitor-inconsistency complaint surfaced Omarchy's own
`Bar.qml` (`/usr/share/omarchy/shell/plugins/bar/Bar.qml`): it uses
`Variants { model: Quickshell.screens }`, instantiating one full `Panel.qml`
component *per monitor* -- confirmed against this machine's real 3-monitor
setup (DP-2/49", HDMI-A-1/27", DP-1/34"). Each instance holds independent
`statusDoc`/polling state, so a change on one monitor can take up to the
full `refreshIntervalSec` (default 900s = 15min) to be reflected on the
others -- a real but mild staleness issue on its own.

The more severe part: each Panel.qml instance *also* declares its own
```qml
IpcHandler { target: "brenoperucchi.omabackup" }
```
with the identical target string. QuickShell only ever activates ONE
IpcHandler per target name, process-wide -- confirmed directly with a
minimal headless probe (two `IpcHandler` blocks sharing one target, in one
file, run under `qs -p` with no display), which produced the literal
warning:
```
Handler was registered but will not be used because another handler is
registered for target iptest
```
**Scope check from round `omabackup-37`'s review, and it enlarged the
finding**: the impact above, as first written, named only
`tuiFinished`/`tuiHeartbeat`. `omabackup-rev-2` pointed out this
undersells it -- the handler (`Panel.qml:1354-1362`) exposes six
functions, not two: `refresh()`, `collect()`, `toggle()`,
`tuiFinished(action)`, `tuiHeartbeat(token)`, `status()`. All six reach
only the one winning instance when called through
`omarchy-shell brenoperucchi.omabackup <fn>` -- confirmed directly against
the same lines. So the collision is not "the TUI-callback path"; it is
the plugin's *entire* external IPC surface. Concretely: `toggle` is the
same function a bar-icon click already calls in-process on the clicked
instance (which is why that instance always reacts correctly, and why the
observed lag looks like the milder per-instance `statusDoc` staleness
above) -- but an EXTERNAL `omarchy-shell brenoperucchi.omabackup toggle`
call, e.g. from a Hyprland keybinding rather than a bar click, would reach
only the winning instance, and the other monitors' panels would never
learn anything happened at all, not even after their own next poll.
`bin/omabackup-tui`'s `tuiFinished`/`tuiHeartbeat` calls (sent the same
way) hit the identical ceiling: only ONE "winning" monitor's Panel.qml
instance ever receives them, regardless of which monitor's panel actually
opened the Settings/Restore TUI. If the panel that launched the TUI is
not the instance whose IpcHandler won, its own
`finishExternalTui`/`heartbeatExternalTui` never fires -- that panel
instance is stuck showing the TUI as still-running until its own 900s
`externalRecoveryTimer` finally gives up. This plausibly explains both the
newly reported per-monitor toggle/icon divergence and the earlier,
never-formally-resolved "Settings button looked dimmed but was still
clickable" observation from an earlier round -- both are consistent with
one monitor's panel never hearing back from an action it started.

**Explicitly deferred, per the user's own instruction ("Só registrar e
seguir depois").** No fix attempted this round -- recorded here as a
confirmed, reproduced architectural finding for a future round. A real
fix needs a design decision (a single shared IpcHandler surface instead
of one per screen instance? a different target name per screen, with
`bin/omabackup-tui` told which one to call? something else?) that is
outside the scope of what was asked this round.

### Round `omabackup-37` review of the above: one real gap in the `IpcHandler` finding's own scope, closed; one accessibility regression sent back to the user instead of auto-fixed

`omabackup-rev-2` **APPROVE**d outright; `omabackup-rev` raised one P2
finding. Neither disputed the other's silence -- no CONFLITO.

- **CONFIRMADO in substance, diverging on remedy: removing the GitHub-sent
  line took a real keyboard-accessibility path with it.** Both reviewers
  independently reached the same underlying fact:
  `qs.Ui.Button`/`/usr/share/omarchy/shell/Ui/Button.qml:130-132` shows
  its tooltip only on `mouseArea.containsMouse`, `activeFocus` never
  participates, and after the removal `githubDestination`'s error message
  and last-sent age are reachable nowhere else in the file -- a
  keyboard-only user focused on the (still fully `focusable: true`)
  GitHub button can see that something is wrong (the color still changes)
  but not what or when. `omabackup-rev` filed this as P2 with a concrete
  minimal fix (show the same text, gated on the button's own
  `activeFocus` instead of always-on, so it stays invisible for a mouse
  user and answers the actual complaint about clutter). `omabackup-rev-2`
  measured the same fact as P3/non-blocking but objected to the earlier
  writeup's own framing -- filing this as a someday "keyboard-navigation
  pass" nice-to-have undersells it, since the user's original choice
  between "layout bug" and "remove as clutter" never included the
  accessibility trade-off as one of the options. Since this is a
  user-facing product choice made once already on incomplete information,
  not a pure code-correctness defect, it was NOT auto-fixed -- taken back
  to the user instead, with `omabackup-rev`'s own minimal-fix shape
  offered as the concrete option to accept or decline.
- **ÚNICO, applied: the `IpcHandler` finding's own impact section named
  only `tuiFinished`/`tuiHeartbeat`, undersizing the real blast radius.**
  `omabackup-rev-2` verified the handler exposes six functions, not two
  (`refresh`, `collect`, `toggle`, `tuiFinished`, `tuiHeartbeat`,
  `status`), all sharing the identical one-winner-per-target ceiling --
  independently re-confirmed by reading `Panel.qml:1354-1362` directly.
  `toggle` specifically maps to the user's own reported symptom when
  called externally (a keybinding, not a bar click, which already works
  in-process on the clicked instance). The writeup above was broadened in
  place to name all six functions and the `toggle` connection, rather
  than being left to undersell the scope for whoever picks this up next.
- **Confirmed, not disputed: the `passCount` root-cause analysis holds.**
  `omabackup-rev-2` did not take the writeup's word for it -- reread
  `bin/omabackup:585-587`'s classification loop directly, confirmed both
  `probe_stale` and `probe_scheduled` emit `pass` findings unrelated to
  file coverage, and confirmed by ancestry (not just same-day timestamps)
  that the sentence's own commit is an ancestor of both. `omabackup-rev`
  did not comment on this point at all -- silence, not disagreement.
- Both reviewers independently reran `./test/run.sh`: **1314 passed, 0
  failed**, matching what was reported before the round.

Not escalated to the user as a CONFLITO -- there wasn't one; the two
reviewers converged on the same fact and differed only on remedy/severity,
which is exactly the kind of product judgment this project routes back to
the user rather than resolving as a review dispute.

### Panel reorg: version into the title row, "Recent activity" promoted and expanded by default — 2026-09-02

The user's own answer to round-37's accessibility question went further
than picking one of the three narrow remedies offered: instead of
restoring a standalone "GitHub sent ..." line, they proposed folding that
information into "Recent activity" (defaulted to open), and separately
asked to merge the OmaBackup/Omarchy version into the panel's title row,
dropping the migration watermark from display. Per explicit user
instruction, this went through a `herdr-ask` design consultation
(round `omabackup-13`) *before* any code was written, not just a code
review after -- both reviewers approved the direction but each found real,
code-verified problems the initial plan draft missed. Full reasoning for
every point below is in `docs/plans/rustling-doodling-sparkle.md`
(retained, not a throwaway scratch file for this entry) -- this is the
condensed record.

**Accessibility, resolved for real this time.** `omabackup-rev` proposed
building a real keyboard-operable disclosure control for the section
header. `omabackup-rev-2` found something more basic and verified
independently before trusting it: this panel's keyboard model
(`PanelKeyCatcher`, `/usr/share/omarchy/shell/Ui/PanelKeyCatcher.qml`)
intercepts Tab/Backtab unconditionally before any descendant sees them --
it is a semantic-signal dispatcher a panel must wire up itself for
cursor-style navigation, and `Panel.qml` wires only `onCloseRequested`/
`onTabRequested` (→ `switchPanel()`, between top-level panels, not
controls)/`onTextKey`. All six `focusable: true` occurrences in
`Panel.qml` are genuinely dead configuration -- there is no path by which
any of them can ever receive focus today. This settles the disagreement:
the button was never keyboard-reachable in the first place, so a
focus-gated remedy (one of the three options originally offered to the
user) would have been a no-op, and the user's own chosen remedy
(always-visible text, gated on nothing but the section being open) was
the *only* one of the three that could have worked. No focusable control
was added.

**Two real defects the design consultation caught before they shipped:**
the empty-log placeholder ("Nothing logged yet.") would have rendered
directly under the new GitHub status line and read as contradictory on
any configured-but-empty-log state (the normal first-run case) -- fixed
by renaming it to "No activity logged yet." rather than adding a new
`visible` condition, since the reworded text stays true either way. And
`toggleActivity()` was still calling `settingsRevealTimer.restart()`,
inherited unchanged from before the relocation; that timer scrolls to the
Flickable's *bottom*, which only made sense while this section lived
there -- after relocating it near the top, expanding it while "Current
settings" was also expanded would have scrolled away from the section
just opened. The call was removed from `toggleActivity()`; `toggleSettings()`'s
own use of the same timer is untouched.

**The `headRow` merge needed real width protection, not a live look.**
`headRow` (the status dot + "OmaBackup" title) has no fixed width of its
own and the `ToggleSwitch` is a sibling anchored independently to the
right -- nothing reserved space between them. Both reviewers found this
independently; `omabackup-rev-2` traced a concrete failure path a live
look on this machine would not catch (`Style.fontToken()` returns a
`shell.toml` font-size override unscaled, while the panel's own width
scales by a different factor -- a user who overrides just the caption
size widens the row without widening the panel). Fixed by anchoring the
Omarchy-version text between `headRow.right` and the toggle's left edge
with `elide: Text.ElideRight`, rather than folding it into `headRow`'s own
Row layout -- the same protection the row it replaced already had
(`width: parent.width - versionButton.width - ...`), just expressed with
anchors since `headRow` itself has no width to subtract from. Proven with
a new headless probe (`test/qml/title-row-version-elides.qml`) at a
realistic narrow width, confirming eliding, not overlap.

**The `watermark` property's planned removal was justified with a claim
the code contradicts.** The original reasoning was "confirmed
technical/opaque ... not restore-relevant on its own." Both reviewers
independently read `lib/restore.sh`'s `_restore_verdict` and found the
watermark is compared by the *same function*, the *same way*, for the
*same purpose* as the Omarchy version -- it drives the `same`/`forward`/
`behind` verdict and causes an outright refusal when unreadable or
malformed. This project has one exact precedent this session for a
correct-sounding justification quietly outliving the fact that grounded
it -- the "N checks passed" line, closed just one round earlier -- so it
was not repeated here: the real reason to drop it from the compact
display line is narrower and still correct (a raw epoch is unreadable,
not irrelevant), the `watermark` readonly property was **kept**, not
deleted, and this entry states the corrected reason plainly for the
record.

**What actually shipped**, all in `Panel.qml`: the OmaBackup version
button and Omarchy version text moved into the title row (version button
label shortened to just the version number and shrunk to caption size,
deliberately, not a reuse of its previous body-sized default); the
now-empty runtime-identity row was deleted; "Recent activity" relocated
from the footer to right after the primary actions/GitHub button, and
`activityExpanded` now defaults to `true`; a GitHub status line (the same
text/colour logic the round-37 removal took out) became the first line
inside the relocated section, gated the same way as the rest of its
content; the empty placeholder was reworded. `test/panel.test.sh` gained
new structural anchors for all of the above (the `activityExpanded`
default flip, `toggleActivity()`'s exact minimal body, the relocated
GitHub line plus reworded placeholder, absence of the raw watermark
string) and a new headless probe for the width-protection contract;
`test/qml/activity-section-collapses-and-shows-lines.qml` was extended
with GitHub-status phases crossed against log populated/empty/error
states. Full suite: **1318 passed, 0 failed**.

- **New open item, deferred deliberately, not started**: six
  `focusable: true` occurrences in `Panel.qml`
  (`Panel.qml:1592,1599,1617,1647,2142,2159` as of this round) are
  confirmed dead configuration -- `PanelKeyCatcher` eats Tab before any
  descendant sees it, and `Panel.qml` wires none of the
  `onMoveRequested`/`onActivateRequested` signals a real intra-panel
  keyboard navigation model would need. A future "make this panel
  keyboard-navigable" project should start from those two signals, not
  from `focusable`, which does nothing today.
- **Honest residual, not a defect**: a user who manually re-collapses
  "Recent activity" loses the keyboard-only path to the GitHub
  destination's status again, until they reopen it. "Resolved by
  default," not "resolved unconditionally" -- the section defaulting open
  is what closes the gap, not anything inherent to the control itself.

### Round `omabackup-38`: the code-level review of the panel reorg, and a real load-bearing bug caught before it shipped

`herdr-review-dispatch` was run against the implementation above (not the
design -- that was round `omabackup-13`, before any code existed).
`omabackup-rev` finished within the round's timeout with three findings;
`omabackup-rev-2` finished a genuinely complete, thorough verdict (245
lines, ending in its own natural closing sections) but past the
dispatcher's 1200s wait, so the automated round exited 1 -- read directly
from disk rather than redispatched, since the file was evidently done, not
truncated. `omabackup-rev-2`'s own verdict: **APPROVE, three P3s, none
blocking.** All findings from both reviewers were applied; nothing was
disputed between them (no CONFLITO), and nothing was escalated to the
user.

- **CONFIRMED the hard way -- read the real component before trusting the
  claim.** `omabackup-rev`'s P1: the version `Button` moved into `headRow`
  had `font.family`/`font.pixelSize` set on it. Read
  `/usr/share/omarchy/shell/Ui/Button.qml` directly: it is a
  `BorderSurface` (a `Rectangle` subtype), not `Text`, and exposes
  `fontFamily`/`fontSize` as its own plain properties -- there is no
  grouped `font` property on it at all. `font.family`/`font.pixelSize`
  were invalid assignments that silently failed to apply, meaning the
  intended caption-size downsizing never actually took effect --
  `omabackup-rev-2`'s own width measurements in the design consultation
  had assumed it did. Fixed: `fontFamily`/`fontSize`, matching the real
  component's contract. The probe that should have caught this
  (`test/qml/title-row-version-elides.qml`) used a plain `Text` as a
  stand-in for the button, which happily accepts `font.*` -- a real gap in
  what a hand-maintained mirror can catch, not something worth chasing
  further here (importing the real `qs.Ui` component tree into a
  standalone probe is a bigger change than this bug warranted).
- **CONFIRMED independently by both reviewers, from different angles, and
  actually fixed rather than just documented.** `omabackup-rev`'s P2 and
  `omabackup-rev-2`'s own P3 both found the same gap: the first fix
  (round `omabackup-13`) protected the trailing Omarchy-version *text*
  from overlapping the toggle, but the version *button* had moved
  *inside* `headRow`, which still has no width cap of its own -- under a
  wide enough font-token override, `headRow`'s own content (the button
  specifically, being its rightmost child) could reach the toggle before
  the protected text even comes into play. `omabackup-rev-2` measured the
  actual threshold (~doubling font tokens; the real panel has roughly
  200px of slack) and judged it P3 given the toggle is declared after
  this group and stays on top and clickable either way -- but explicitly
  asked for the residual to be documented with the same clarity the
  probe's own comment already gave it, not fixed. Since a proper fix was
  cheap and the two reviewers had already done the hard part (finding and
  bounding it precisely), it was fixed anyway: `headRow` and the Omarchy
  text now live together inside one `titleGroup` Item, itself anchored
  between the parent's left edge and the toggle's left edge with
  `clip: true`. The common case still elides the Omarchy text gracefully,
  unchanged; the pathological case (headRow itself too wide) now degrades
  to an abrupt clip instead of ever visually overlapping the toggle.
  `test/qml/title-row-version-elides.qml` gained a fourth phase at a
  deliberately pathological width (150px, below headRow's own natural
  width) proving `titleGroup`'s own bounds never cross the toggle and that
  clipping is actually enabled, not just present in source.
- **ÚNICO, applied: a test anchor that was stricter than its own stated
  intent.** `omabackup-rev-2`'s finding: the `toggleActivity()` regression
  matched the function's exact multi-line body, including whitespace --
  any reformatting (a comment, reindentation) would fail it with a
  misleading message blaming a `settingsRevealTimer` call that was never
  the actual cause. Counted: it was the only multi-line literal match
  among 66 `== *'…'*` patterns in the file -- new precedent, not existing
  convention. Fixed by extracting just the function's own body (`sed`,
  the same technique already established for `_into_cleanup` in
  `test/restore.test.sh`) and asserting only the two things that actually
  matter: `activityExpanded` is still toggled, and no
  `settingsRevealTimer` call is in the body -- immune to formatting.
- **ÚNICO, applied: a pre-existing gap in the version button's own
  `enabled` guard, caught because the button was already being touched
  this round.** `_tool_version()` (`bin/omabackup:106-109`) falls back to
  the literal string `"unknown"` when the manifest can't be read; that
  string never reaches Panel.qml's `"?"` fallback (`root.toolVersion`
  only becomes `"?"` when the whole `tool` object is missing from the
  status document, not when its version field itself says `"unknown"`),
  so the button stayed enabled and copied the word "unknown" to the
  clipboard in that failure mode. Present verbatim since before this
  round; not introduced here. Fixed with a one-line guard widening
  (`!== "?" && !== "unknown"`) and a new structural anchor, rather than
  left as a separate follow-up, since the line sat directly inside the
  block already being edited.
- `omabackup-rev-2` also flagged, with full detail, that their own
  independent `./test/run.sh` run showed **1314 passed, 4 failed**
  against the **1318 passed, 0 failed** reported -- reconciled exactly
  (1314 + 4 = 1318, same test set). Root-caused, not waved off: four
  concurrent `./test/run.sh` invocations were running on this machine at
  the time (the reviewer's own plus others), and the four failing
  assertions were both signal-timing-sensitive (`took 40s` against an
  expected few seconds). Re-ran the two affected files alone under lighter
  load and both passed clean, confirming the failures were contention, not
  a real regression from this diff -- worth remembering as an operational
  note: this project's habit of running the full suite from multiple
  agents/rounds concurrently on one machine can itself produce flaky
  timing-sensitive red, unrelated to whatever diff is under review.

Full suite after every fix above: **1319 passed, 0 failed**.

### Round `omabackup-39`: verifying round 38's own fixes surfaced a genuinely new bug -- the second correction round in a row that found a real defect, not just polish

Dispatched specifically to verify round 38's fixes, not as a fresh
open-ended review. `omabackup-rev` found two things; `omabackup-rev-2` was
not consulted for this specific round (round 38's verification was a
single-reviewer dispatch). Both findings were real and were fixed; this
is correction round 2 of this implementation's own 2-round budget.

- **CONFIRMED, and a real one: `titleGroup`'s own introduction (round 38's
  fix for the headRow-overlap gap) silently broke the toggle's vertical
  anchor.** `ToggleSwitch` still read
  `anchors.verticalCenter: headRow.verticalCenter`, but `headRow` stopped
  being `ToggleSwitch`'s sibling the moment it moved inside `titleGroup` --
  QML anchors only resolve against a parent or a true sibling. Verified
  live, not just accepted on the reviewer's word: running the probe
  produced the exact runtime warning firsthand, `Cannot anchor to an item
  that isn't a parent or sibling`, and the toggle silently fell back to
  its unrelated default vertical position instead of centering. The
  probe's own horizontal-only assertions stayed green throughout, which
  is exactly how this hid from round 38's own (green) suite run. Fixed:
  `anchors.verticalCenter: titleGroup.verticalCenter` -- a true sibling of
  `ToggleSwitch`, and geometrically identical to the original intent
  since `titleGroup`'s height equals `headRow`'s implicitHeight and both
  centers coincide. `test/qml/title-row-version-elides.qml` gained an
  explicit vertical-centering assertion across every phase (not just the
  horizontal ones it already had) -- confirmed to discriminate by mutating
  a copy back to the broken reference and observing the same warning plus
  a real ~9-11px vertical offset, not a rounding artifact.
- **CONFIRMED, applied: the new width-protection probe was a self-
  contained mirror with no structural anchor on the real `Panel.qml`.**
  Reverting only the real file's `titleGroup`/`clip` structure back to
  round 13's pre-fix form would have left the probe's own independent
  copy of that structure intact and still green -- proving nothing about
  the file it was meant to guard. Fixed with a new anchor in
  `test/panel.test.sh` checking the real source directly for `titleGroup`
  with `clip: true` (ordered, since an unrelated earlier `clip: true`
  already exists on the containing Flickable) and the corrected
  `anchors.verticalCenter: titleGroup.verticalCenter` reference. The same
  finding also pointed out phase 4 never asserted that `headRow`'s content
  actually exceeded `titleGroup`'s own width at the test's chosen
  container size -- it could have passed even if the clip were never
  truly exercised. Fixed with an explicit `headRow.implicitWidth >
  titleGroup.width` precondition check, confirmed to discriminate by
  mutating a copy with `clip: false` and observing the phase fail for the
  stated reason.

Full suite after these fixes: **1320 passed, 0 failed**.

**Stopped here rather than continue self-directed correction.** This
project's own review discipline caps self-directed correction at 2 rounds
before checking with the user, even with findings still theoretically
open -- and this made that concrete rather than procedural: round 38
caught a real, load-bearing bug in the first implementation attempt
(invalid `Button` property names); round 39, run specifically to *verify*
round 38's fixes, caught a second real bug *introduced by fixing the
first one* (the broken anchor). Two rounds in a row surfacing genuine
defects, not diminishing-returns polish, was exactly the signal this
project's own protocol exists to catch before a third autonomous pass
compounds whatever the next one might miss -- so this was taken back to
the user rather than continued alone.

### Round `omabackup-40`: a user-authorized 3rd verification round -- the real code is now confirmed clean, but the regression test written to guard it was not

The user explicitly authorized one more round past the normal budget
("Mais uma rodada de verificação"), given the pattern above. Both
reviewers converged on the same finding; nothing was disputed.

- **CONFIRMED by both reviewers, independently, and it is a genuinely
  ironic one.** The structural anchor added in round 39 to guard the
  `titleGroup`/toggle anchor fix,
  `"$PANEL_SOURCE" == *'anchors.verticalCenter: titleGroup.verticalCenter'*`,
  matched this file's own explanatory comment about the fix ("anchors.
  verticalCenter: titleGroup.verticalCenter, not headRow.verticalCenter",
  written directly above the real property to document *why* the change
  was made) just as well as it matched the real code. Reverting only the
  actual property back to the broken `headRow.verticalCenter` reference,
  with the comment left in place, kept the test green -- the more
  carefully the fix was documented, the more certain the false pass
  became. `omabackup-rev-2` proved this by running the exact test
  condition against a real mutated copy and observing it report `ok`.
  Fixed with an ordered pair anchored to `id: toggleSwitch` (the id line
  sits between the comment and the real property, so only the genuine
  code line can complete the match) -- both reviewers independently
  verified this exact form; confirmed once more directly before landing
  it, mutating a copy back to the broken anchor and observing the new
  form correctly fail where the old one did not.
- **`omabackup-rev-2` also did the most thorough verification this whole
  implementation has had, and reported it clean.** Loaded the real
  `Panel.qml` against the actual `qs.*` components (not a hand-maintained
  mirror), with a minimal stub only for the one Wayland-dependent type --
  zero anchor warnings anywhere in the file. Confirmed this harness
  actually detects the class of bug at all by reintroducing round 39's
  broken anchor into a copy and observing the exact warning at the exact
  line. Cross-checked by enumerating all 18 id-based anchor references in
  the file and walking the whole `titleGroup`/`headRow`/`toggleSwitch`
  tree edge by edge -- every one resolves against a real parent or
  sibling, no binding loops. Also corrected their own round-39 suggestion
  in passing: a `Loader.status === Ready` probe would NOT have caught
  either this round's bug or round 39's -- anchor violations are runtime
  warnings, not load errors, so `status` stays `Ready` regardless. A real
  guard needs both a successful load AND an empty anchor-warning capture.
- Both reviewers reconfirmed the epsilon and geometry work from round 39
  hold up under direct measurement (`omabackup-rev-2`: the vertical-
  centering epsilon sits 3x above the real rounding error and 7x below
  the broken-anchor signal, "não mascara regressão real nem produz falha
  falsa"), and that the `clip: true` half of the round-39 anchor is
  correctly ordered against the unrelated Flickable clip earlier in the
  file -- only the `titleGroup.verticalCenter` half needed the fix above.
- **Same operational note, a third time in a row**: `omabackup-rev-2`'s
  own independent `./test/run.sh` again showed 4 failures (signal-timing
  assertions in `bundle.test.sh`/`panel.test.sh`) that vanished when the
  same two files were rerun alone -- reconfirmed as contention from
  multiple concurrent full-suite runs on this machine, not a regression,
  for the third consecutive round. Recorded again, not acted on further
  here -- explicitly the suite owner's call, not a finding of this unit
  of work.

Full suite: **1320 passed, 0 failed.** Genuinely done now: this was a
test-only fix (the real `Panel.qml` code was independently confirmed
clean by real-component loading, not just re-reading), and no further
round was dispatched.

### Three marketplace security findings closed: an unbounded manifest read, an unbounded `git push`, and a checksum sidecar that trusted its own download host — 2026-09-06

`HANCORE-linux` (marketplace security reviewer) re-scanned the validated
commit (`3a3625e`) after the `validated` label was refreshed (see below)
and found three new blockers, none overlapping the earlier rounds'
findings -- these are in code the earlier reviews never reached.
(https://github.com/omacom/omarchy-plugin-marketplace/issues/3968#issuecomment-5560428690)

- **`lib/artifacts.sh` -- the same decompression-bomb shape `_zstd_extract`
  already closed for restore, but in the LISTING path, which never got the
  fix.** `_artifact_manifest_file` ran `zstd -dc | tar -xO ./manifest.json`
  with no byte cap or timeout, once per matching file in a `dir`
  destination -- a mount this tool shares with other processes by design.
  A crafted archive could consume unbounded CPU/disk before ever being
  marked invalid. Fixed with the same `head -c` byte cap +
  `timeout --kill-after` idiom `_zstd_extract` (`lib/bundle.sh`) already
  established, scaled down for what this call actually needs: 1 MiB
  (`OMABACKUP_ARTIFACT_MANIFEST_MAX_BYTES`, a real manifest is a few
  hundred bytes) and 10s (`OMABACKUP_ARTIFACT_MANIFEST_TIMEOUT_SEC`, one
  small named member, not a whole restore). The dead, never-called sibling
  function `_artifact_manifest` (returned bytes through a bash variable,
  zero call sites) was deleted rather than also patched -- fixing code
  nothing calls was not the point.

  Proven properly, not just asserted: a real 50MB-decompressing bomb named
  exactly `manifest.json`, directly against `_artifact_manifest_file`
  (mirroring `lib/bundle.sh`'s own bomb test shape) -- confirmed the old
  code wrote the full 50,000,000 bytes and returned success (`rc=0`), and
  that `valid:false` alone would NOT have caught this (non-JSON content
  fails jq's shape check regardless of whether the byte cap did anything,
  so the CLI-level outcome looks identical either way). The real proof is
  direct: the new code returns non-zero and the written file stays under
  2MB for a 1MB cap. An end-to-end CLI test confirms the bound is actually
  wired into `artifacts --json` at the default cap too, not just reachable
  by calling the internal function directly.

- **`lib/destinations.sh` -- `git push` with no timeout, and
  `omabackup-push.service` with no `TimeoutStartSec`.** An unavailable or
  hostile configured remote could hold the scheduled push timer
  indefinitely, and unbounded output growth risked shell memory. Fixed
  `_push_github` with the same `timeout --kill-after` idiom (120s default,
  `OMABACKUP_PUSH_TIMEOUT_SEC`), plus a `tail -c` cap on the captured
  output (8 KiB default, `OMABACKUP_PUSH_OUTPUT_MAX_BYTES` -- the useful
  diagnostic line in a failed push is what git prints LAST, not first).
  Added `TimeoutStartSec=300` to the systemd unit as the outer,
  destination-agnostic ceiling covering the whole `push` invocation, not
  just the github step.

  Proven with the same fake-git PATH-shadow technique this file's own
  credential-redaction tests already established: a fake `git` that sleeps
  30s on `push` is killed within 10s wall-clock under a 2s
  `OMABACKUP_PUSH_TIMEOUT_SEC` override, and push correctly reports
  failure rather than a false success. Confirmed the test actually
  discriminates by running the exact same scenario against the OLD,
  unwrapped `_push_github` directly: it was still running past 8 real
  seconds when an outer test-harness timeout had to kill it by force --
  proving `OMABACKUP_PUSH_TIMEOUT_SEC` genuinely had no effect before this
  fix. A separate fake `git` producing 50,000 bytes of failure output
  confirms the captured/redacted output stays under 3,000 characters for a
  1,000-byte cap.

- **`test/vm/build-golden.sh` -- the ISO's "expected" checksum was fetched
  from the same server that serves the ISO.** If `--sha256`/
  `OMARCHY_VM_ISO_SHA256` was not supplied, the script fetched a checksum
  sidecar from `iso.omarchy.org` -- the identical host serving the ISO
  itself. A compromise of that one server could swap both files together,
  and this script would have "verified" nothing while still booting the
  result as an unattended installer. Test-only tooling (never runs as
  part of the distributed plugin), but still in the scanned repository.
  Fixed by removing the auto-fetch entirely: the existing
  canonical-hex-64 validation now becomes the only path when no hash is
  supplied, so it fails closed with a clear, actionable message instead of
  silently trusting the download host's own claim about itself. The
  `--sha256` usage text and this file's own header comment were updated to
  match; two new static-content tests in `test/vm.test.sh` (matching this
  file's own established convention of not actually running the KVM-
  dependent builder end to end) confirm the auto-fetch code is gone and
  the fail-closed contract is documented in its place.

**A real regression these fixes exposed in an unrelated part of the test
suite, found and fixed before considering this done.** Two existing
`restore.test.sh` tests globally PATH-shadow `head` for an entire
`omabackup restore` TUI session, corrupting or growing a source file on
every `head -c` call, to simulate a corrupted/growing private snapshot at
one specific call site (`bin/omabackup:2061`'s snapshot copy). The new
`lib/artifacts.sh` fix above also calls `head -c` now, through a pipe,
inside `artifacts_json` -- which the same restore TUI loop calls on
*every* iteration, well before a backup number is even chosen. The
unscoped stubs corrupted/grew the source during that unrelated listing
call too, breaking both tests for a reason that had nothing to do with
what either verifies (`corrupt-snapshot session exited 124`; a frozen-size
assertion mismatched because the source had already grown before the real
freeze point ran). Confirmed this was a real regression, not
environmental flakiness, by stashing the fix and reproducing 255 passed
on clean `HEAD` for the exact same file. Fixed by scoping both stubs to
`[[ ! -p /dev/stdin ]]` -- the snapshot-copy call reads from a plain file
redirect, while both the new listing call and `_zstd_extract`'s own
existing extraction call read from a pipe -- a purely mechanical,
reliable distinction that needed no knowledge of which specific call is
running, only how its stdin is connected.

Full suite: **1329 passed, 0 failed.**

### Round `omabackup-41` review of the three security fixes: a real bug in the fix itself, caught by both reviewers, then a second real bug found in the reviewer's own suggested remedy -- verified live before landing, not taken on either side's word

Both reviewers converged on the same critical defect in the `lib/artifacts.sh`
fix above; `omabackup-rev` also found a separate credential-leak bug and two
real robustness gaps, and `omabackup-rev-2` found a latent correctness gap
in the `lib/destinations.sh` fix. Nothing was disputed between them --
no CONFLITO.

- **CONFIRMED by both reviewers, independently: the byte cap in
  `_artifact_manifest_file` sat on the wrong side of `tar`, rejecting
  legitimate bundles.** `head -c` originally sat BETWEEN `zstd -dc` and
  `tar -xO`, capping the raw decompressed TAR STREAM tar is allowed to
  read to LOCATE `./manifest.json` -- not what `tar -xO` actually
  extracts. A real bundle's total size is unbounded on purpose
  (`build_bundle` includes the whole `repo.bundle`, the dotfiles repo's
  complete git history, which only grows), and `tar -C stage -cf - .` has
  no `--sort`, so the manifest's own position in the archive is whatever
  `readdir` happens to return. `omabackup-rev-2` reproduced this end to
  end: a real, non-malicious 3MB artifact with `manifest.json` placed
  after other content was reported `valid:false` ("corrupt or truncated
  archive") and vanished from the restore TUI's own artifact list --
  indistinguishable from a genuinely corrupt backup, for a backup that
  was completely intact. Independently reproduced here too (a 2MB
  artifact, same failure).

  The reviewer's own suggested fix -- move the cap after `tar -xO`, add
  `--occurrence=1` so tar stops scanning the instant it finds the member
  -- was tested against all four relevant scenarios before landing, not
  applied as given, because that testing found `--occurrence=1` itself
  introduces a NEW bug: it makes `tar` exit the instant it is satisfied,
  which closes `tar`'s own stdin while `zstd` may still be mid-write --
  `zstd` then gets its own SIGPIPE (141) purely from `tar` stopping
  early, and `pipefail`'s "rightmost non-zero" rule surfaces that
  incidental 141 as the pipeline's own status even though `tar` itself
  (position 1) exited 0. Measured directly: `--occurrence=1` against the
  same legitimate 2MB fixture reported `pipestatus: 141 0 0` -- a
  perfectly good backup, marked unrestorable again, by a different
  mechanism than the original bug. Fixed by moving the cap after `tar
  -xO` WITHOUT `--occurrence=1`: without it, `tar` reads its input
  through to natural EOF regardless of when it finds the member, so
  `zstd` is never cut off for a benign reason (`pipestatus: 0 0 0` for
  the same fixture), and the bomb case pays no meaningful cost for
  dropping it either -- `head -c`'s own early close still bounds the
  pipe within single-digit milliseconds regardless, since nothing
  downstream is still consuming `zstd`'s output past the cap. This also
  preserves a separate, older regression ("a valid frame with trailing
  garbage is marked invalid, not valid:true") without needing to reason
  about it specially: `zstd` still runs to completion and still reports
  real corruption it finds on its own, independent of where in the
  archive the target member happens to sit. Also added `env -u
  TAR_OPTIONS`, matching `_zstd_extract` (`lib/bundle.sh`), for
  consistency -- not demonstrated exploitable on this specific
  invocation, `omabackup-rev-2` tried and could not, but free.

  Three new tests close the gap both reviewers independently flagged as
  untested: a legitimate bundle whose manifest sits past the cap (proven
  to fail under the old code, pass under the new one, and proven the
  `--occurrence=1` alternative would have failed it too), the same
  scenario through the real end-to-end CLI, and trailing-garbage-after-a-
  valid-frame re-verified directly against the reordered pipe.

- **CONFIRMED, `omabackup-rev`: truncating `git push`'s output before
  redacting it could leak a credential fragment.** `dest_redact_output`'s
  own regex requires the `scheme://` prefix to recognize a credential at
  all; `tail -c`, applied before redaction, truncates by raw byte count
  with no idea a URL's credential portion lives at the cut point. A long
  enough message ahead of the real error (git's own transport errors
  routinely repeat the remote URL) is all it takes to cut the `scheme://`
  prefix away while leaving `TOKEN@host/path` intact in what `tail`
  keeps -- unredacted. Reproduced live before fixing: an 8000-byte prefix
  followed by a real credentialed URL, through the original `tail -c |
  dest_redact_output` order, printed the raw token in full. Fixed by
  reordering to `dest_redact_output | tail -c`: `sed` sees each complete
  line as `git` produces it, before any truncation could split one, and
  `tail -c` then only ever discards from the front of an
  already-fully-redacted stream.
- **CONFIRMED, `omabackup-rev-2`: `_push_github`'s failure detection
  silently depended on the caller's own `pipefail` setting.** The
  original fix's `out="$(... | tail ...)" || { ... }` form relies on
  `bin/omabackup`'s global `set -uo pipefail` (line 9) to make `$?`
  reflect `git`/`timeout` rather than `tail` (the pipe's last stage,
  which almost never fails on its own). Reproduced live: with `pipefail`
  explicitly disabled, a `git` killed by `timeout` after genuinely
  hanging was reported as a false success (`rc=0`). Not live in
  production today (`omabackup-rev-2` independently verified all five
  `_had_pf` save/restore blocks in the project correctly leave `pipefail`
  on), but a real latent gap, and inconsistent with the sibling fix in
  the same diff: `_artifact_manifest_file` already sets `pipefail` inside
  its own subshell, self-contained regardless of caller state. Fixed by
  reading `${PIPESTATUS[0]}` inside the same subshell the pipe itself
  runs in (`out="$( ... ; exit "${PIPESTATUS[0]}" )"; rc=$?`) --
  self-contained the same way, and confirmed correct with `pipefail`
  both on and off.
- **CONFIRMED, `omabackup-rev`: `timeout`/`head` were never declared as
  required tools**, even though `_artifact_manifest_file` (this same
  round's own fix) now depends on both, and `cmd_restore_tui` never
  declared ANY tool dependency at all before calling `artifacts_json` in
  its own listing loop. A system missing either tool made every manifest
  read look like a corrupt archive instead of the CLI naming the actual
  missing dependency. Fixed: `require_tools jq find zstd tar timeout
  head` added to both `cmd_artifacts` and the start of
  `cmd_restore_tui`, with a new test proving the dependency error (not a
  corrupt-archive symptom) is what a minimal `PATH` actually produces.

**Two further findings from `omabackup-rev`, deliberately deferred rather
than folded into this round:**

- **The per-file timeout in `_artifacts_for_dest`'s loop does not bound
  the AGGREGATE listing time across multiple slow/malicious files in one
  shared destination.** N files that each block until their own timeout
  keep one `artifacts` call busy for roughly N × 15s, with no overall
  deadline, count limit, or honest "partial listing" state to report
  when a budget like that runs out.
- **The new `timeout`-created process groups in `lib/artifacts.sh` and
  `lib/destinations.sh` do not forward HUP/INT/TERM the way
  `_zstd_extract` (`lib/bundle.sh`) already does for the identical
  shape.** A caller cancelled mid-listing or mid-push (Ctrl-C, or the TUI
  wrapper itself being killed) could leave `zstd`/`tar`/`git` running in
  the background for up to their own full timeout, since neither new
  `timeout` invocation forwards a received signal into the process group
  it created.

Both are real and both reviewers' own severity read (P2, not P1) is
correct: neither is the unbounded-resource-exhaustion shape HANCORE's
original findings described (both new call sites already have a hard
wall-clock ceiling regardless of caller behavior), and this project's own
history already staged an identical improvement as a separate, later
round once before (`_zstd_extract`'s own byte/member caps landed first;
its signal-forwarding came in a subsequent round, not the same one). The
signal-forwarding fix specifically wants a shared, extracted helper
(`omabackup-rev`'s own suggestion) rather than a third hand-copied
implementation of `_zstd_extract`'s already-nontrivial trap-save/PGID-
kill/wait-with-poll logic -- worth doing once, correctly, for a future
round rather than duplicating ad hoc here.

Full suite: **1340 passed, 0 failed.**

### Round `omabackup-42`: verifying round 41's own fixes surfaced a real, deeper tension in the credential fix, plus two bugs in my own verification tests -- all closed, no CONFLITO

Dispatched specifically to verify round 41's fixes. Both reviewers
independently reproduced everything already claimed correct and found
real, additional issues -- `omabackup-rev-2` also used this round to
publicly retract their own round-41 suggestion (`--occurrence=1`) after
reproducing why it was wrong, which is worth recording in its own right.

- **CONFIRMED, `omabackup-rev`: reordering to redact-before-truncate
  (round 41's own fix for the credential leak) reopened the memory bound
  the byte cap existed to hold.** `dest_redact_output` is `sed`, which
  must buffer a complete LINE before it can emit or redact any of it --
  running it before the byte cap meant a single, unterminated
  pathological line was no longer bounded by that cap at all. Confirmed
  live under a deliberately small 20MB `ulimit -v`: a single unterminated
  line reaching `dest_redact_output` before any truncation aborted with
  "cannot allocate memory" (200MB reproduces this reliably; 5MB sits in a
  flaky boundary zone depending on process/heap layout, confirmed both
  ways). This is exactly the unbounded-memory shape HANCORE's original
  finding was about, just relocated from "the shell holds the raw bytes"
  to "sed holds the raw bytes." Fixed with a genuinely different design,
  not another reordering of the same two filters: bound the RAW byte
  stream with `head -c (cap + 1)` FIRST -- before any line-buffering
  filter ever sees it, the same technique `_artifact_manifest_file`
  already uses for the identical reason -- and only if that raw capture
  came back longer than the cap (truncation genuinely happened) discard
  the first line of it outright (or the whole thing, if no newline exists
  at all) before `dest_redact_output` ever runs. A truncation point can
  only ever land inside git's first line under this capture shape, so
  discarding that first line removes any partial credential it might
  hold, and `sed` only ever processes an already-small, already-bounded
  buffer regardless of how it's shaped. This closes both properties
  instead of trading one for the other: bounded memory (proven again
  under the same 20MB `ulimit -v`, now with no allocation failure) and no
  credential leak (existing redaction tests re-verified against the new
  design, all still passing).
- **CONFIRMED, `omabackup-rev`: the SIGPIPE-based bomb detection in
  `_artifact_manifest_file` cannot reliably catch truncation right at the
  cap boundary.** Whether `head -c` cutting the stream reaches back as a
  SIGPIPE through tar/zstd depends on pipe-buffer timing, not just on
  whether the true content exceeds the cap -- confirmed live: a manifest
  exactly cap+1 bytes long, whose truncated cap-byte prefix happened to
  still read as complete, valid JSON on its own, produced `pipestatus 0 0
  0` (no SIGPIPE anywhere) and was accepted as valid despite genuinely
  exceeding the limit. Fixed by reading one byte MORE than the real cap
  and explicitly checking the WRITTEN file's own size afterward: if it
  reached `cap + 1`, the true content was at or past the limit regardless
  of which exit codes did or didn't fire. This does not replace the
  exit-status check -- that still catches missing members and zstd's own
  real corruption -- it closes the one class those statuses cannot:
  silent, unsignaled truncation. Two new tests (exactly at the cap stays
  valid, exactly one byte over is rejected) use a small test-only cap so
  the fixture stays cheap.
- **CONFIRMED, `omabackup-rev`: the credential-truncation regression test
  added in round 41 did not actually discriminate.** Its 8000-byte prefix
  under an 8192-byte cap meant the whole ~58-byte credentialed URL always
  fit inside what `tail -c` kept, regardless of ordering -- it passed
  against both the fixed order and the original vulnerable order,
  proving nothing. Fixed with a precisely computed fixture (500 bytes of
  noise + an exact URL, a 40-byte cap) that lands the cut specifically
  inside the credential token, past the `scheme://user:` prefix
  `dest_redact_output` needs to recognize it at all -- confirmed this
  exact fixture leaks a token fragment under the old order and does not
  under the new one before landing it.
- **CONFIRMED, `omabackup-rev`: the `pipefail`-independence regression
  test added in round 41 passed for the wrong reason.** Capturing
  `_push_github`'s own stdout ("0" on success) immediately followed by an
  unredirected `printf %s $?` (also "0" on success) concatenated both
  into the literal string `"00"` with no separator -- `[[ "$GHPF_RC" !=
  0 ]]` reads that as "not equal to the string 0" and passes on exactly
  the false-success case the test exists to catch. Fixed by redirecting
  `_push_github`'s own stdout to `/dev/null` before capturing `$?`, and
  tightened the assertion to `== 1` (the function's own real failure
  code) rather than the weaker `!= 0`.
- **CONFIRMED, `omabackup-rev-2`: `timeout`/`head` are `coreutils`, not
  packages under their own binary name -- the missing-dependency install
  hint would have suggested `pacman -S timeout`, a package that does not
  exist.** `_pkg_for`'s fallback echoes the bare tool name for anything
  not in its explicit mapping table. Fixed by adding `timeout`/`head`/
  `realpath` → `coreutils` and `find` → `findutils` to that table --
  `realpath`/`find` had the identical pre-existing gap in already-shipped
  `require_tools` calls elsewhere, closed in the same table while it was
  already being touched for `timeout`/`head`.
- **`omabackup-rev-2`'s own round-41 suggestion (`--occurrence=1`) was
  independently retracted, by them, in this round.** Their own
  reproduction confirmed the shipped fix (no `--occurrence=1`) is correct
  across all four scenarios, and confirmed exactly why their own earlier
  suggestion was wrong: their round-41 test fixture happened to place
  `manifest.json` as the LAST member in the archive, the same favorable
  ordering the original bug required, not the adversarial one --
  "ironicamente, é o mesmo erro de método do achado que eu tinha acabado
  de fazer." Recorded here because the honest correction matters as much
  as the finding.

**One further finding from `omabackup-rev-2`, deliberately deferred and
folded into the already-open aggregate-timeout item below, not fixed
this round:** without `--occurrence=1`, `tar` keeps scanning the rest of
the archive looking for further occurrences even after finding a small,
early `manifest.json` -- measured: an 877KB archive whose tiny manifest
sits before ~25GB of incompressible padding still cost 9.2s of CPU per
listing call, and was still accepted as valid. The byte cap offers no
protection against this shape at all (it only bounds what is written,
never what must be read to confirm there is nothing more to find), so
only the existing per-file `timeout` bounds it today, and that bound is
per file, not per listing. `omabackup-rev-2` measured a concrete,
tested fix for a future round rather than asking for it now (their own
words: "não estou pedindo que entre agora... registro como trabalho
próprio, com a medição pronta"): `--occurrence=1` together with an
explicit `PIPESTATUS` check that accepts `zstd`'s incidental 141 only
when `tar` itself exited 0 (i.e., distinguishing "SIGPIPE because tar
finished early" from "SIGPIPE because something really broke") --
measured to cut the 877KB/25GB fixture from 9.2s down to 2ms while still
correctly rejecting the bomb, missing-member, and trailing-garbage
cases.

Full suite: **1347 passed, 0 failed.**

### Round `omabackup-43` (user-authorized 3rd verification round): the credential leak is back, via a different mechanism, and both reviewers say the iterative approach itself has stopped working -- stopped here, not fixed again solo

This round found the `_push_github` fix from round 42 is not actually
correct, on two independent lines of evidence, and both reviewers'
closing remarks say the same thing in different words: this specific
function has now failed three rounds in a row, each fix closing one of
three competing properties while reopening another, and what is missing
is not another patch but a written specification of the properties
together. No CONFLITO between the reviewers -- they converged on the
same defect from different angles and neither was disputed.

- **CONFIRMED by both reviewers, independently: the "discard the first
  line if truncation happened" remedy protects the wrong end of a
  `head -c` capture.** `head -c` keeps the FIRST `cap+1` bytes and cuts
  the stream's OWN END -- so when truncation happens, it is the LAST
  captured line that is split, not the first. The round-42 fix discarded
  the first line unconditionally, leaving a truncated LATER line (which
  can hold a mid-cut credential) to reach `dest_redact_output` intact.
  `dest_redact_output`'s own regex requires a trailing `@` to recognize a
  credential's userinfo at all; a cut that lands before that `@` produces
  no match, and the fragment -- up to and including a COMPLETE token,
  depending on exactly where the cut falls -- passes through unredacted.
  `omabackup-rev-2` swept the cap across a real fixture (`fatal:
  'https://u:ghp_FULLTOKEN@github.com/a/b.git'`) and found a real window
  where the ENTIRE token survives in the clear (cap=40: `[fatal:
  'https://u:ghp_FULLTOKEN]`, no `@` yet, so `dest_redact_output` never
  engages). `omabackup-rev` independently confirmed the identical
  mechanism with a two-line fixture placing the credential on line 2. The
  round-42 test written specifically to catch this does not: its
  own fixture's byte math was computed for a `tail -c` capture (the
  round-41 shape) and never recomputed when the code shipped as
  `head -c` instead -- both reviewers independently ran the exact fixture
  against the shipped code with redaction on AND off and got the
  identical "push failed" result either way, proving the test currently
  discriminates nothing.
- **CONFIRMED, `omabackup-rev`: `head -c` on `git`'s own combined
  stdout/stderr can cut `git` itself off mid-operation.** Unlike
  `_artifact_manifest_file`'s use of the same idiom (reading a static,
  already-decompressed archive -- nothing on the other end of that pipe
  has a real-world side effect from being cut off), `git push` is a live
  operation with a real outcome. Once `head -c` has read its `cap+1`
  bytes it closes its end of the pipe; if `git` is still writing
  (verbose progress, a hook's own output) when that happens, `git`
  receives SIGPIPE on ITS next write and typically dies to it, since it
  installs no handler -- potentially before the push itself finishes, or
  before its own exit code can be trusted to reflect whether the push
  actually landed. Reproduced live: a producer writing 200,000 bytes
  before its own `exit 0` was cut short and reported as a generic
  failure.
- **CONFIRMED, `omabackup-rev`: unvalidated arithmetic on a user-supplied
  cap can silently reproduce a bug this project already fixed once.**
  `$(( CAP + 1 ))` with `CAP` near the top of bash's signed 64-bit range
  (already accepted by the existing `^[1-9][0-9]*$` validation, which
  checks shape, not magnitude) wraps to a negative number -- and GNU
  `head -c` treats a negative count as "all but the last N bytes," the
  exact opposite of a cap, the identical class of bug `OMABACKUP_RESTORE_MAX_BYTES`
  was hardened against in an earlier round. Reproduced: `CAP=18446744073709551614`
  makes `$(( CAP + 1 ))` evaluate to `-1`.
- **CONFIRMED, `omabackup-rev-2`: the credential-truncation test's OWN
  fixture was computed for the wrong pipe shape a second time.** The
  fixture comment explicitly says "a 40-byte cap keeps only
  `CRETTOKEN@example.com/repo...`" -- true for `tail -c`, the shape the
  fixture was designed against, but the shipped code captures with
  `head -c 41`, which keeps 41 bytes of the leading padding and never
  reaches the credential at all. Confirmed by running the exact fixture
  with redaction on and off and getting the same result either way.
  `omabackup-rev-2`'s own phrasing: the same defect `omabackup-rev`
  reported in round 42 (a fixture that passed against both pipe orders),
  reintroduced by fixing the code without re-deriving the test's own
  arithmetic to match.
- **Verified correct, no new finding: the `cap+1`-byte size check for
  `_artifact_manifest_file`'s own boundary gap (round 42) holds under
  exhaustive testing** (`omabackup-rev-2`, every offset from `cap-2`
  through `cap+50` produced the right accept/reject decision, including
  confirming the decision comes from the written size, not from `jq` or
  any exit code), **and the `_pkg_for` mapping and the `pipefail`-
  independence test fix are both solid** (both reviewers).

**Both reviewers' closing observation, not itself a finding but the
reason this stops here rather than continuing to a 4th self-directed
round:** this is the fifth consecutive round in which fixing one
property of this exact ten-line function broke a different one --
redact-then-truncate leaked a credential; truncate-then-redact reopened
the memory bound; the current bound-then-discard-a-line design leaks a
credential again, via the opposite end of the same mechanism. Three
properties are in real, simultaneous tension (bounded memory, a
credential must never be split by truncation, and the USEFUL diagnostic
is what git prints last, not first), and `omabackup-rev-2` explicitly
declined to prescribe another quick swap after testing the obvious one
(`head -c` → `tail -c` alone) and finding it independently broken by a
different bug (command substitution stripping trailing newlines
under-detects truncation when the cut lands exactly on a line boundary).
Their own recommendation: a written specification of what all three
properties actually require simultaneously, with one test per property
that genuinely discriminates -- not another reactive pipe-order swap.
Nothing was fixed in response to this round; `_push_github`'s output
handling is unresolved and known-broken (the credential leak) as this
entry is written.

Full suite otherwise unaffected: **1347 passed, 0 failed** (the broken
credential-truncation test still reports green, per both reviewers'
own explicit warning -- it does not currently exercise the code path
that leaks).

### `_push_github`'s output handling redesigned around the user's own call: drop the live-diagnostic property instead of continuing to trade memory-safety against credential-safety

Presented with round 43's finding (both properties cannot hold
simultaneously under a `head -c` capture, and the obvious alternative
`tail -c` fails for a fourth, different reason `omabackup-rev-2` found
before suggesting it), the user chose the third option offered:
**stop trying to satisfy all three properties in one pipe.** Terminal and
persisted-state output on a failed push become a fixed, generic message
("push failed (see log for details)"); the real, redacted output goes to
this project's own persistent log (`lib/log.sh`) instead, one line at a
time.

**The redesign**, not a fifth pipe-order swap: `git push`'s combined
stdout/stderr now redirects to a plain temporary FILE, never a pipe.
This closes the round-43 finding neither prior design addressed at all --
`omabackup-rev`'s point that piping into `head -c` risks SIGPIPE-ing
`git` itself mid-write, a live operation with a real side effect, unlike
`_artifact_manifest_file` reading an already-static archive. A file
redirect has no reader to close early, so `git` always reaches its own
real exit code, confirmed live with a fake `git` writing 400 lines of
chatter before a completion marker: the marker exists every time,
regardless of how small the output cap is set. Once `git` has actually
exited, the file is read with `tail -c (cap + 1)` -- now provably safe,
since there is no live writer left to interrupt -- and if that came back
longer than the cap, the FIRST line of the truncated chunk is discarded
(matching `tail -c`'s own truncation direction correctly this time: it
keeps a stream's END and cuts its START, so the line at risk is the
first one, the opposite of the `head -c` case rounds 41/42 dealt with).
What remains is read one complete line at a time and each line is
redacted and appended to the log via the existing `_log_write` primitive
-- no line-buffering filter ever sees more than one already-small,
already-verified-complete line at once, and there is no pipe left in the
command that actually runs `git` at all, which also fully retires the
`pipefail`/`PIPESTATUS` question three rounds spent getting right: `git`'s
own `$?` is now the whole story.

Verified directly against all four properties before landing: a cap sweep
(5 to 100 bytes) across the exact fixture `omabackup-rev-2` used to prove
a full credential token could leak found no leak at any point; the same
200MB-unterminated-line fixture from round 42 stays memory-safe under
`ulimit -v 20000` (now with no `sed`-driven allocation at all, since
`tail -c` reads a completed file, not a live stream); `git` was confirmed
to always reach its own natural completion regardless of cap size.

**A second, independent finding from the same round, fixed at the same
time in both affected files:** `omabackup-rev` found that neither
`ARTIFACT_MANIFEST_MAX_BYTES` (`lib/artifacts.sh`) nor
`DEST_PUSH_OUTPUT_MAX_BYTES` (`lib/destinations.sh`) validated an
override's MAGNITUDE, only its shape (`^[1-9][0-9]*$`) -- a value near
bash's signed 64-bit boundary makes each file's own `$(( cap + 1 ))`
wrap to a negative number, and GNU `head`/`tail -c` treat a negative
count as "all but the last N bytes," the exact inverse of a cap. This is
the identical class of bug already closed once for
`OMABACKUP_RESTORE_MAX_BYTES` (`lib/bundle.sh`) -- reproduced live in
both new locations (`CAP=18446744073709551614` making `$(( CAP + 1 ))`
evaluate to `-1`) and fixed with the same length-then-range validation
pattern `_log_tail`'s own `LOG_TAIL_MAX_LINES` check already established,
bounded at 1 GiB for both (far more headroom than either legitimate
default -- 1 MiB, 8 KiB -- could plausibly need, nowhere near the
overflow boundary even after `+ 1`).

New tests: a cap sweep proving no credential leak in the real CLI
end-to-end; a completion-marker test proving `git` is never cut off
mid-write; one arithmetic-overflow regression per file, each asserting
the override falls back to the safe default rather than resolving to a
negative number. The now-obsolete "sanitizes Git transport controls
before printing a push failure" test (checking the terminal, which no
longer carries git's own text at all) was replaced with two: one
confirming the terminal message is now the fixed generic form, one
confirming the control-character-sanitization property moved to where
git's own text actually goes now -- the log entry.

Full suite: **1354 passed, 0 failed.**

### Round `omabackup-44`: verifying the file-redirect redesign found the credential leak back for a FOURTH time, via a fourth mechanism -- fixed with the same idiom `_artifact_manifest_file` already established; one more finding left open by the user's own choice

User-authorized verification round on the redesign above. Both reviewers
independently converged on the same root cause for the same property
that has now broken four rounds running:

**P1, CONFIRMADO by both reviewers -- the truncation guard never fires
on git's own output, because it always ends in a newline.**
`raw="$(tail -c "$(( CAP + 1 ))" -- "$tmpfile")"` followed by
`(( ${#raw} > CAP ))` looks sound, but bash's command substitution
strips `raw`'s trailing newline unconditionally -- and since `git`'s
combined stdout/stderr always ends in `\n`, the byte count of `raw` is
always exactly `CAP`, never `CAP + 1`, regardless of how much was
actually cut. The guard is therefore dead code in the ordinary case: the
first line of a truncated capture is never discarded, and whatever
`https://` fragment survives the cut is the only thing standing between
a full credential and the log. `omabackup-rev-2` measured this directly
against a plain 80-byte fixture (guard fires only when the source file
has no trailing newline at all) and then against the CLI end-to-end with
the project's own test fixture, reproducing leaks at caps 33-37 --
including the complete token in the clear at cap 28. `omabackup-rev`
reached the identical root cause independently and reproduced the same
leak window (23-36) against a different fixture.

**The fix**, tested by `omabackup-rev-2` across 192 combinations (2
fixtures × caps 5-100) plus a multi-line case before being proposed:
detect truncation off the file's own size (`stat -c %s -- "$tmpfile"`,
read before the file is deleted), not off the post-substitution string
length. This is not a new idiom -- it is the exact technique
`_artifact_manifest_file` (`lib/artifacts.sh`) already uses for its own
post-pipe size check, established two rounds ago for an analogous
problem. Applied as a two-line change: capture `sz` via `stat` right
before `raw` via `tail -c`, and gate the first-line discard on
`sz > CAP` instead of `${#raw} > CAP`.

Verified live before landing, with the reviewer's own reproduction
fixture: a cap sweep from 5 to 100 against `fatal: 'https://u:ghp_FULLTOKEN@github.com/a/b.git'`
found zero leaks with the fix applied. Confirmed the two updated tests
actually discriminate -- reverted just this one guard back to `${#raw}`
(not the whole file's other rounds of work) and re-ran: both new/updated
tests failed exactly as expected against the reintroduced bug, then
passed again once the fix was restored.

**P2, CONFIRMADO by both reviewers -- the credential-leak tests were
checking a surface the round-43 redesign had already made safe by
construction, so they proved nothing about redaction.** Both the cap
sweep ("no cap in the 5-100 byte range leaks...") and the mid-URL
truncation test ("a credential is redacted even when it sits inside
output...") asserted against the CLI's own stdout and
`.lastError.message` -- but since round 43's redesign, the terminal only
ever prints the fixed generic string and `.lastError.message` is derived
from that same string, so both surfaces are safe unconditionally,
whether or not `dest_redact_output` or the truncation guard work at all.
The token was reaching the log the entire time these tests reported
green. Fixed by pointing both tests at
`$STATE/log/omabackup-<date>.log` instead -- the only surface git's own
text still reaches -- matching the pattern the adjacent
"sanitizes Git transport controls before writing a push failure to the
log" test already established. Per `omabackup-rev`'s own suggestion,
also added a positive assertion (a high cap where the URL fits whole and
must appear in the log, redacted) proving the log-write path is
genuinely exercised, not just silent-and-therefore-passing.

**One more finding, ÚNICO (`omabackup-rev` only), left open by the
user's own explicit choice rather than folded into this round:**
because `git push`'s combined output now redirects straight to a plain
temp file with no cap applied during the write itself, a hostile or
misbehaving remote could grow that file for as long as `git` keeps
writing -- bounded by `DEST_PUSH_TIMEOUT_SEC` (120s default) in wall-clock
terms, but not in bytes, before `tail -c` ever gets to look at it. This
moves the resource-exhaustion risk the original memory-bound property
was protecting against from process memory (round 41's `sed`-based OOM)
to disk/tmpfs -- a different resource, not eliminated. `omabackup-rev-2`
did not independently flag this; not disputed, simply not raised. Not
fixed this round: the user chose to apply only the tested, converged,
low-risk P1 fix and its matching test correction, and to leave this
second, differently-shaped concern (which would need either a bounded
streaming consumer or an `ulimit -f`-style file-size cap on the
`git`-running subshell) open rather than attempt a same-round fix on a
function that has now seen four consecutive rounds of one-property-
breaks-another.

New/changed tests: the cap-sweep test now reads the log instead of
stdout, plus a new positive-preservation test alongside it; the mid-URL
truncation test now reads the log instead of stdout/`.lastError.message`.

Full suite: **1353 passed, 0 failed.**

### Title row's "OmaBackup" text sat 4.5px above the rest of the row -- a real screenshot, reported and fixed the same session

User reported the title row looked "desorganizada" in a real panel
screenshot: the status dot next to "OmaBackup" was not horizontally
aligned with the rest of the line. Reproduced headlessly against the
REAL `qs.Ui.Button` and `qs.Commons.Style` (not the test suite's own
invented mirror values) before touching anything:

```
headRow h=28
dot        centerY=14
titleText  centerY=9.5   <- 4.5px high
versionBtn centerY=14
omarchyTxt centerY=14
```

Root cause: a `Row` positions children on the x-axis only, and never
touches `y`. The status dot, the version `Button` and the trailing
Omarchy text all carry `anchors.verticalCenter: parent.verticalCenter`
-- the "OmaBackup" `Text` was the only child of `headRow`
(`Panel.qml:1544-1549`) that did not, so it kept its default `y = 0`
(top-aligned) instead of centering. This stayed invisible for as long
as the title happened to be the row's tallest child; it stopped being
one once the version button moved into `headRow` (the panel reorg
round, `herdr-ask omabackup-13`): `qs.Ui.Button` is a `BorderSurface`,
not a `Text` -- caption text plus `controlPaddingY` (6) twice plus its
own reserved border insets, measured headlessly at 52×28 for a "0.4.2"
label against the title's own 75.5×19 at `Style.font.title` (14px, not
the arbitrary 18 the existing probe mirror used). The Button, not the
title, has set this row's height since that round -- the misalignment
has likely been live since then, just not reported until this
screenshot. Fixed with one `anchors.verticalCenter` on the title
`Text`; confirmed live in the same headless probe, delta drops from
4.5px to 0.5px (Qt's own whole-pixel anchor rounding).

The existing regression probe (`test/qml/title-row-version-elides.qml`)
did not catch this because its own hand-maintained mirror was not
faithful to the real components it stands in for: `pixelSize: 18` for
the title (real default: 14) and a bare `Text` for the version button
(real: a `qs.Ui.Button`, 28px tall against the title's 19px) -- in that
invented shape the title WAS the tallest child, so a missing vertical
anchor on it could never show up. Rebuilt the mirror with the measured
real dimensions (52×28 button, 75.5×19 title at 14px) and added an
explicit assertion that every child of `headRow` shares one vertical
center, checked in every phase (wide, `versionCopied`, narrow). Proved
it discriminates: reverted the title's anchor in the probe alone,
watched `titleCenterY` land at 8 against `dotCenterY`/`buttonCenterY`
at 14 and the phase fail; restored, watched it pass at 14 across the
board.

Two adjacent points raised in the same conversation, checked and left
as they are: the status dot staying accent-colored instead of
returning to muted after the earlier GitHub destination fix is correct,
not a regression -- `warnCount > 0` (the `omasession` no-remote finding
below) independently keeps it lit, per the dot's own documented rule
("colour here always means work to do"); and a plugin's `probe_plugins`
finding cannot be suppressed per-plugin today (`lib/probes.sh` has no
exclusion mechanism for it, unlike the compositor probe's
`is_excluded`) -- corrected after initially telling the user otherwise.

Full suite: **1353 passed, 0 failed.**

### Session resumed from the security-audit handoff — 2026-09-13

Read the predecessor's handoff and this plan in full. The handoff reports
two confirmed audit findings awaiting the user's decision: inherited PATH
resolution in the entry points/services, and `_push_dir`'s final `mv`
without `-T`. Neither fix nor its scope has been approved; neither was
implemented or independently re-tested during this context-only resumption.
Consult the original session history selectively if more evidence is needed.

Checkout observed at `8f9f12f`, manifest `0.4.3`, with no tracked changes
before this note and an existing untracked `docs/plans/` directory, left
untouched. No tests, review round, commit, or push were run this session.

### Audit hardening approved and implemented — 2026-09-13

After the user approved the two findings and a consultation with the
OmaSession maintainer agent, this checkout now closes both surfaces.

- Production entry points (`bin/omabackup` and `bin/omabackup-tui`) now use
  `#!/usr/bin/bash -p` and replace `PATH` with exactly `/usr/bin:/bin`, before
  configuration or libraries load. Those are package-manager directories for
  every required tool and Omarchy helper; `/usr/local` was intentionally
  removed because it is local policy, not this trust boundary. The few nested
  Bash invocations in artifact and bundle operations also use `bash -p`, so
  an inherited `BASH_FUNC_*` cannot revive inside a child shell. This initial
  version's `EnvironmentFile=` ordering claim was corrected in round 46; see
  the authorized remediation note below.
- The first version exposed `OMABACKUP_TEST_ALLOW_INHERITED_PATH=1` as an
  environment seam. Review round 45 correctly found that any caller (and the
  services' `EnvironmentFile=`) could set it to disable both controls. It was
  removed from shipped code. `test/run.sh` instead makes a disposable full
  checkout, strips the two PATH assignments only in that test copy, and keeps
  the original checkout available to regressions that must exercise the
  production executable. This preserves fixture shims without a production
  opt-out or a route for a faulty test to commit in the real checkout.
- Every final, atomic publication that replaces a file now uses `mv -T --`.
  This includes `_push_dir`'s destination artifact, destination state,
  configuration, bundle cache, publish normalization, restore journals, and
  the installed service refresh. A stage-directory assembly move remains a
  plain `mv`, because its destination is intentionally a directory rather
  than a final name being published. Round 45 also found the same temporary
  symlink opening before `last-sync` and `coverage.json`; both now unlink the
  predictable `.tmp` before redirecting, matching the existing destination,
  publish, and restore writers.
- The original regressions failed against the pre-fix tree: `deps.test.sh` had
  **13 passed, 2 failed** (the counterfeit `git` ran and static path policy
  was absent), and `destinations.test.sh` had **89 passed, 2 failed** (a final
  symlink-to-directory captured the temporary artifact). After the fixes,
  those focused suites report **15 passed, 0 failed** and **91 passed, 0
  failed**, respectively. The review additions prove that the obsolete seam
  value still cannot select a fake `git`, an imported `git` function is not
  run, and service ordering makes the fixed PATH prevail. They also preplant
  `last-sync.tmp` and `coverage.json.tmp` links; a controlled removal of the
  two new unlinks produced **2 failures in each** focused suite, then both
  passed when restored. `bash -n` is clean. The final complete suite reports
  **1363 passed, 0 failed**.
- `manifest.json` is now version `0.4.4`, as required for a visible plugin
  update.

Blind parallel review round `omabackup-45` returned request changes. Its
confirmed service/seam finding and the accepted additional issues (imported
Bash functions, child Bash calls, and the two remaining predictable `.tmp`
writes) are incorporated above. Correction round 2 is the remaining gate
before commit, push, and the follow-up on the plugin issue.

#### Review round `omabackup-46` (correction round 2 of 2): not approved

The two reviewers did not approve the corrected diff. Their overlapping
evidence confirms that `bash -p` on the entry points does not sanitize the
startup environment inherited by descendants: the two `/bin/bash -c` launcher
calls in `bin/omabackup-tui` still accept both `BASH_ENV` and imported
functions, and packaged Omarchy helper scripts with ordinary Bash shebangs
can do the same. The explicit wrapper child needs `-p`; any broader cleanup
must protect helpers as well, rather than assuming the privileged parent
clears their environment.

They also independently corrected round 45's systemd assumption:
`EnvironmentFile=` overrides `Environment=` regardless of textual order.
The entry point's unconditional PATH reset remains the actual effective
defence, but the units, their comments, and the static line-order regression
must not claim otherwise. `omabackup-rev-2` additionally showed that the same
`EnvironmentFile` still exports policy variables such as
`OMABACKUP_SECRETS_DENY` before the CLI's allow-list parser can see them;
that reopens the documented toothless-deny-list path on timer runs.

Three smaller unique findings were accepted as valid but not yet implemented:
the test-copy `sed` must prove it altered exactly the expected assignments;
the predictable destination stamp redirect needs the same no-follow atomic
write treatment as the other state writers; and dependency specs should call
the executable directly rather than `bash "$OB"`, which bypasses its
privileged shebang.

The review protocol caps this at two correction rounds. No further code,
commit, push, or issue comment had been made after round 46 until the user
explicitly authorized the following remediation cycle.

#### Authorized remediation after review round `omabackup-46`: awaiting final review

The user authorized the fixes despite the normal two-round cap. Both entry
points now inspect `/proc/$$/environ` before configuration or helpers load;
if `BASH_ENV` or any `BASH_FUNC_*` entry was inherited, they re-exec through
`env -i` and `bash -p` with only those startup hooks removed. This protects
ordinary Bash descendants as well as the privileged entry point. The TUI's
two CLI launchers also explicitly use `bash -p`.

The systemd services no longer have `EnvironmentFile=` at all. The CLI is the
one place that parses `~/.config/omabackup/env`, accepting only repository and
destination location values; the units retain an explicit package-only PATH as
defence in depth. This prevents a timer invocation from receiving policy
overrides before the CLI can reject them.

`test/run.sh` now proves each copied entry point had exactly one production
PATH assignment and export before stripping them for fixtures, then proves
both are absent. The destination ownership stamp rejects an existing or
dangling final link and writes through a temporary file followed by `mv -T`;
retention likewise requires a regular, non-link stamp. Dependency specs now
execute their fixture binary directly, preserving its privileged shebang.

New regressions initially failed: `deps.test.sh` reported **15 passed, 3
failed** (unit import, unverified test-copy patch, and TUI `BASH_ENV`), while
the dangling-stamp scenario created the outside victim. With the remediations,
the focused suites report **18 passed, 0 failed** and **93 passed, 0 failed**
for `deps.test.sh` and `destinations.test.sh`, respectively. `bash -n` and
`git diff --check` are clean. The normal foreground complete suite reports
**1367 passed, 0 failed**. A further blind parallel Herdr review remains
required before commit, push, and the marketplace follow-up.

#### Review round `omabackup-47`: remediating its confirmed boundary findings

Both reviewers found that the first startup-scrub implementation replayed raw
`/proc/$$/environ` entries straight into `env -i`. A malformed entry without
`NAME=VALUE` syntax could therefore become `env`'s command; one reviewer also
demonstrated option-shaped input. New `test/deps.test.sh` constructs an actual
raw `execve` environment with `BASH_ENV=/dev/null` and `/usr/bin/printf` as a
malformed entry. It failed against the first scrub (`rc=0`, with `printf`
running) and now requires exit 126 and the explicit invalid-entry diagnostic.
Both entrypoints validate every retained entry's name, remove the complete
Bash startup state (`BASH_ENV`, functions, shell options, trace settings and
other shell startup hooks), and use `env -i --` for the re-exec boundary.

One reviewer also found that the new destination-stamp writer ignored an
`rm` failure before redirecting its predictable temporary name. The new
destination regression plants that temporary symlink, makes only its unlink
fail, and proves the external victim stays unchanged. `_push_dir` now
short-circuits before the redirect if unlinking failed or a temporary entry
remains. The final stamp continues to use `mv -T`, and a backup still succeeds
without granting retention ownership when stamping cannot complete.

The unique `SHELLOPTS`/`PS4` observation was measured through the actual
privileged entrypoint as well: `bash -p` normalizes inherited `SHELLOPTS`
before it launches an ordinary Omarchy helper, so the claimed helper execution
does not reproduce in the shipped path. The scrub now removes those values
nevertheless, so the re-exec boundary does not depend on that interpreter
detail. The reviewer’s `/proc` recovery concern is documented as a deliberate
fail-closed boundary, not silently treated as an approval condition.

Post-remediation focused runs are **19 passed, 0 failed** for
`deps.test.sh` and **94 passed, 0 failed** for `destinations.test.sh`; syntax
and whitespace checks are clean. The normal foreground full suite reports
**1369 passed, 0 failed**. Final parallel review remains required before
publication.

#### Review round `omabackup-48`: approved core hardening; final writer gap closed

`omabackup-rev-1` approved the round after retesting the raw `execve`
payloads, conventional contaminated environments, the stamp unlink failure
and the procfs diagnostic. `omabackup-rev-2` also confirmed that the three
round-47 issues were closed and considered the security work authorized, but
identified two follow-ups. Its proposed `SHELLOPTS` coverage path does not
reproduce through the shipped `#!/usr/bin/bash -p` entrypoint: privileged Bash
normalizes the inherited option before it can reach an ordinary helper. The
scrub still removes that state, but no mirror-only regression was added for a
path that is already closed by the interpreter.

The other follow-up was valid: `dest_state_write` and `restore_record` still
ignored a failed unlink before redirecting their predictable temporary names.
Permanent regressions now plant each temporary symlink, make only its `rm`
fail, and prove the outside victim remains unchanged. They failed before the
fix (`destinations.test.sh` **94 passed, 1 failed**; `restore.test.sh` **255
passed, 1 failed**) and pass after it (**95 passed, 0 failed** and **256
passed, 0 failed**). Both writers now short-circuit and report ordinary write
failure instead of opening a retained temporary entry. Syntax and whitespace
checks remain clean. The normal foreground release suite reports **1371
passed, 0 failed**.

#### Review round `omabackup-49`: approved for release

Both reviewers approved the final writer fixes. The sole remaining unique
observation was a non-blocking coverage request for every startup-state name
in the scrub case. It was evaluated against the actual privileged entrypoint:
`bash -p` already normalizes `SHELLOPTS` before a helper can inherit it, so
removing that extra scrub arm does not reproduce the claimed helper execution
path. The scrub retains the defence in depth, but this release does not add a
mirror-only assertion for interpreter behavior that the end-to-end boundary
already prevents. No finding blocks commit, push, or the marketplace follow-up.

Released as `ea472fa5aad383ffe21a88a2852491a462af5179`
(`fix: harden startup and atomic writes`) on `main`, pushed to `origin` after
the final reviews. The marketplace follow-up was posted on issue
`omacom/omarchy-plugin-marketplace#3968` as
`issuecomment-5652785873`, asking `@HANCORE-linux` to re-review the updated
commit. The pre-existing untracked `docs/plans/` directory remains excluded.

## Open questions for the user, not yet decided

- **`_push_github`'s temp file has no byte cap while `git` is still
  writing to it** (full writeup above, round `omabackup-44`, 2026-09-06):
  the file-redirect redesign that closed the SIGPIPE and pipefail
  questions moved the old memory-exhaustion risk (round 41's `sed`-based
  OOM) to disk/tmpfs instead of eliminating it -- a hostile or hung
  remote can grow the temp file for up to `DEST_PUSH_TIMEOUT_SEC` (120s
  default) before anything caps it. Found by `omabackup-rev` only, not
  disputed by `omabackup-rev-2`, and deliberately left unfixed this round
  by the user's own choice -- would need either a bounded streaming
  consumer (reintroducing some of the complexity the file redirect was
  meant to avoid) or an `ulimit -f`-style file-size cap on the
  `git`-running subshell.
- **`lib/artifacts.sh`/`lib/destinations.sh`'s new `timeout`-wrapped process
  groups don't forward signals, and `_artifacts_for_dest`'s per-file
  timeout has no aggregate ceiling** (full writeup above, rounds
  `omabackup-41`/`42`, 2026-09-06): a cancelled listing/push can leave
  `zstd`/`tar`/`git` running in the background up to their own full
  timeout. Separately, and measured precisely in round 42: without
  `--occurrence=1`, `tar` scans a matched file's ENTIRE remaining archive
  even after finding an early `manifest.json`, so a small manifest ahead
  of a large amount of padding still costs real CPU per file (measured:
  877KB archive, ~25GB of padding after the manifest, 9.2s of CPU, still
  accepted as valid) -- the byte cap does not protect against this shape
  at all, since it only bounds what gets WRITTEN, never what must be READ
  to confirm nothing more is there. N such files in one shared
  destination multiply that cost, with no overall budget or honest
  partial-listing state when a cap like that is exceeded. Both P2/P3 (a
  hard wall-clock ceiling already exists either way), deferred rather
  than folded into either round. `omabackup-rev-2` measured a concrete
  fix for the CPU-cost half in round 42, tested but not applied:
  `--occurrence=1` together with an explicit `PIPESTATUS` check accepting
  `zstd`'s own incidental SIGPIPE (141) only when `tar` itself exited 0 --
  cut the 877KB/25GB fixture from 9.2s to 2ms while still correctly
  rejecting the bomb/missing-member/trailing-garbage cases. The
  signal-forwarding half still separately wants a shared helper extracted
  from `_zstd_extract`'s own existing logic (`lib/bundle.sh`), not a third
  hand-copied implementation.
- **Multi-monitor `IpcHandler` collision** (full writeup above, 2026-09-01):
  every per-monitor Panel.qml instance declares an `IpcHandler` with the
  same target, so only one instance ever receives ANY of the six exposed
  IPC functions (`refresh`/`collect`/`toggle`/`tuiFinished`/
  `tuiHeartbeat`/`status`), not just `bin/omabackup-tui`'s completion
  callbacks -- confirmed via a real headless probe. Deferred by the user's
  own request ("Só registrar e seguir depois"); needs a design decision
  (shared handler vs. per-screen target vs. another approach) before a fix
  is attempted.
- **Dead `focusable: true` / no intra-panel keyboard navigation** (full
  writeup above, 2026-09-02): `PanelKeyCatcher` intercepts Tab before any
  descendant sees it, and `Panel.qml` never wires
  `onMoveRequested`/`onActivateRequested` -- all six `focusable: true`
  occurrences in the file do nothing today. Confirmed via direct code
  reading during the `herdr-ask omabackup-13` design consultation, not
  started as a fix.
- `_into_cleanup`'s round-33 fix works correctly for what it does, but is
  still not CALLED from several real `cmd_restore` failure paths (the
  `--json` preview path; several apply-setup failures before the state/
  base/backup/quar directories exist) -- and separately, if `mkdir -p
  "$into"` itself only partially succeeds, the function starts its climb
  at the wrong point. Auditing and extending cleanup coverage across
  `cmd_restore`'s many failure paths is its own small project, not
  something absorbed into round 34's fix cycle (see that round's own
  writeup above for the full finding).
- What path should the first `dir` destination actually point at?
- Should the systemd timer auto-commit (`sync --commit` unattended) or only
  auto-collect-and-diff, leaving commit to a manual action/keypress until
  there is more trust in the pipeline? Same question now applies to `push`
  separately, since it runs on its own timer.
- `omabackup`'s two oldest commit messages are in Portuguese (the rest of the
  repo was translated retroactively). Rewriting history is now a worse deal
  than it was: the installed plugin is a clone of this branch and pulls from
  it, so a force-push breaks it for zero gain. Leaning toward leaving them as a
  record of how the project started.
- `configs/nvim/lazy-lock.json` is excluded by the manifest but still tracked
  in `omarchy-personal` from the sync.sh era, frozen at a stale state.
  `git rm --cached` it, or keep the old snapshot?
- The three `configs/opencode/` files the repo ignores: adjust that
  `.gitignore` so the backup can store them, accept the hole and let the
  warning stand, or declare them excluded so the warning stops being noise?
- **Panel.qml process/output hardening, live verification still needed**:
  this session confirmed the mechanism against real, headless QuickShell
  (`qs -p`, no display) and against the real installed 0.3.1-1 library
  source directly, but the actual panel, live, on a real bar, triggering a
  real timeout or a real oversized output, has not been exercised -- both
  reviewers were explicit that the QML wiring itself (property binding
  order, the dynamically created killer Process's lifecycle, `busy`'s
  visible state during a TERM→KILL sequence) is not verifiable by reading
  code alone.

### README badge (2026-09-14)

Added the upstream **Built for Omarchy** badge to `README.md`, using the
revision-pinned SVG supplied by `tcballard/omarchy-badges`.

### Lock-file audit against the OmaSession requirement (2026-09-15)

The OmaSession maintainer requirement for lock files is structural: open the
basename once with `O_NOFOLLOW` from an already validated directory descriptor,
then preserve that fd through the critical section; a safe check followed by a
Bash `exec N>path` still reopens the name and leaves a TOCTOU window.

OmaBackup has the same unsafe final open in exactly three places:
`lib/log.sh:147` (`.prune.lock`), `lib/log.sh:210` (per-action failure lock),
and `lib/config.sh:1194` (`destinations.json.lock`). A local reproduction with
`.prune.lock` planted as a symlink truncated its external target, confirming the
mechanism. These paths do not cross a privilege boundary, so this is local
integrity/sabotage rather than privilege escalation; that lowers severity but
does not meet the same-file discipline the maintainer requested for OmaSession.

The conclusion after the `herdr-ask` design consultation is to apply the same
structural lock treatment to all three locks. `mkdir -m 700` alone is not
enough: it narrows only directory creation and does not reject a pre-existing
symlink or close the unsafe open.

The remediation now uses `lib/lock.py`/`lib/lock.sh`: the helper walks and
validates the lock directory by descriptor, opens the basename once with
`O_NOFOLLOW` and no truncation, rejects symlinks and non-regular lock objects,
then execs a hidden OmaBackup child with the descriptor preserved on fd 9.
The interpreter is resolved through the pinned system `PATH` and run with
Python isolated/no-site flags, so inherited `PYTHONPATH`, `PYTHONHOME`, user
site files, and `sitecustomize` hooks cannot execute at this boundary.
`lib/log.sh` and `lib/config.sh` run their existing critical sections through
that child, so Bash only calls `flock` on the inherited descriptor. Permanent
regressions live in `test/locks.test.sh` and cover all three preplanted
symlink cases, FIFO refusal, mutual exclusion, no truncation, fd preservation,
and ignored Python startup hooks. The logging paths also check the shared
runtime before suppressing their best-effort errors: when `python3` is absent,
failure coalescing stops without inventing `.last-*` state, while ordinary log
appends remain available and one actionable warning is emitted per process.
The focused lock suite reports 18 passed; the focused log suite reports 115
passed; the complete suite reports 1391 passed, 0 failed. The bundle tool
fingerprint also includes `lib/*.py`, with a regression proving that edits to
`lock.py` invalidate the cache key; the focused bundle suite reports 120
passed. Herdr review rounds 50, 51 and 52 approved the lock mechanism; the
round-52 dependency concern was resolved through the required scout analysis
and documented regression before commit.

### Board audit and review preflight (2026-09-16)

The OpenBoard for this project contains three live tasks. T21 (`blocked` / Need
you) tracks publication of the lock hardening; its implementation, permanent
regressions, and `./test/run.sh` validation are complete, while the push and
issue follow-up remain open. T22 (`blocked` / Need you) is the owner of the
pending decision to publish `18ffb87` to `origin/main`. T23 (`blocked` / Need
you) preserves the real follow-up to issue #3968 after publication, gated on
that push. None is obsolete or may be marked done without the corresponding
human decision or follow-up.

Each task now records its objective, evidence, next step, and completion
criterion in the board notes. Evidence remains the local commit `18ffb87`, the
published issue comment, and the full-suite result of 1391 passed and 0 failed;
the pre-existing untracked `docs/plans/` directory remains outside the commit.

The formal board-plan review was first attempted as `omabackup-53`, but the
dispatcher aborted before sending requests because `omabackup-rev-1` changed
profile during reset (`gpt5.6luna` → `gpt6astra`). No `verdict.md` exists for
that attempt. After the profile stabilized, rounds `omabackup-54` and
`omabackup-55` produced valid board/documentation vereditos. Their findings
were applied: the snapshot now includes literal notes and round history, T22
owns the push decision, T21's completion criterion requires publication, T23
is gated on publication, and the PLAN update has an explicit board step. The
automatic scout analysis `omabackup-17` then returned **INCERTEZA** on three
remaining semantic choices: whether T21's criterion must include step 6,
whether cancellation means archive/reformulate or `done`, and whether T22 ends
at the decision or stays open through the push. Those points are recorded in
the board notes and await Breno's decision. No review preflight failure is
treated as a verdict, and no destructive action is taken from it.

### Read-only comparison with `huey-holdings-llc/omabackup` (2026-09-17)

The public repository at `https://github.com/huey-holdings-llc/omabackup` was
inspected at its `main` tip (manifest `0.8.0`). It is a separate implementation
with a different plugin id and data contract, not a drop-in update for this
checkout. Its center is a daily `snapshot` over `allowlist.txt`, drift
categories and popup triage; this project remains centered on the declarative
group manifest, live-reader coverage probes, version-coupled restore quarantine
and derived multi-destination bundles.

Useful ideas to evaluate later: a `setup check` doctor, a stable human/JSON
problem contract, a filename-level credential gate in addition to the existing
history-wide deny-list scan, and a GitHub visibility/push-url gate before a
remote push. Those are recommendations only; no compatibility or migration
between the two data formats was assumed. The external lock implementation
still opens its lock path through Bash redirection, while this repository's
current lock boundary opens the final component with `O_NOFOLLOW` and carries
the descriptor into the critical section; that security property must be kept.
No code, manifest, or backup-data changes were made for this comparison.

### Development plan: evaluate and incorporate selected external mechanisms (2026-09-17)

This plan turns the read-only comparison with
`huey-holdings-llc/omabackup` into bounded work. It does not merge the
external data format, allowlist model, service layout, or lock implementation.
The existing declarative manifest, live-reader coverage, version-coupled
restore quarantine, content-addressed bundles, history-wide secret scan, and
descriptor-safe lock boundary remain the compatibility and security baseline.

#### Phase 0 — design and evidence (current)

1. Review this plan with `omabackup-rev-1` and `omabackup-rev-2` through the
   Herdr review workflow; reconcile findings before implementation.
2. Record the review verdicts, accepted scope, rejected external mechanisms,
   and any unresolved design conflict in this document and on the OpenBoard.
3. Keep the work split into independently reviewable units so each unit has a
   permanent regression specification before code is changed.
4. Acceptance: both reviewer verdicts are present, every finding is marked
   accepted, rejected with evidence, or escalated, and the resulting scope is
   reflected in this document and the board before Phase 1 starts. Any
   unresolved P0/P1 security finding blocks Phase 1 until Breno records an
   evidence-based resolution or explicit owner decision; marking it merely
   “escalated” is insufficient.

#### Phase 1 — remote privacy and push decision gate (P0)

1. Normalize the exact fetch URL, `origin`, and every `remote.*.pushurl` for
   the private backup repository identified by `OMABACKUP_REPO`; this gate
   never governs the public OmaBackup source checkout.
2. Refuse mismatched or ambiguous destinations. Pin the approved remote
   identity and require explicit reauthorization for any change to the
   normalized fetch URL or complete pushurl set, including a private-to-private
   GitHub change. Block non-GitHub remotes by
   default; an explicit trust entry may opt into a deliberately unsupported
   host only when it names the exact normalized fetch URL and complete
   pushurl set, is visible in doctor/status output, and is never presented as
   proof that the destination is private.
3. Probe GitHub visibility immediately before a push using an anonymous,
   canonical API request with redirects restricted to the expected GitHub
   host. Public (`200`) blocks, private or absent (`404`) may proceed, and
   rate limits, network errors, unexpected status, or host changes are
   inconclusive and block that push. A persisted probe from an earlier
   invocation is stale and never authorizes a later push; a fresh conclusive
   probe is required each time. Treat an accepted anonymous `404` as “not
   publicly readable at this exact canonical URL”, not as proof that the
   repository exists or is private; record that semantics in the status
   contract.
4. Bind persisted state to a redacted fingerprint of the normalized fetch URL
   and the complete pushurl set. Persist only a redacted decision reason, the
   last conclusive probe time, and its age in status output and JSON; never
   persist userinfo, tokens, headers, or raw probe URLs. Never weaken the
   existing secret scanner or bundle verification.
5. Run this gate only in the explicit `push` command, before any network
   write. An inconclusive result skips/fails that push with a documented exit
   status; it never makes `push` create a commit and never makes
   `sync --commit` depend on network access. The already-pending T21/T22 push
   remains a separate owner decision.
6. With multiple destinations, apply the decision per destination: a blocked
   GitHub destination is not allowed to receive data, safe `dir` destinations
   may continue, and the aggregate command reports partial failure with a
   nonzero exit and explicit human/JSON per-destination results. A blocked
   destination must never be reported as successful.
7. Acceptance: permanent tests cover URL normalization, every pushurl,
   fingerprint changes, public/404/inconclusive responses, stale state,
   redirects/host changes, redaction, private-to-private reauthorization,
   mixed destination aggregation, and no-network local commit behavior; the
   full suite passes.

#### Phase 2 — filename credential gate (P1)

1. Before enabling the gate, run a read-only migration preflight that detects
   existing credential-shaped paths declared outside `secrets` and reports an
   exact move/remediation. Then add a fail-closed gate before staging is
   published to the backup worktree,
   before any bundle is created, and before any destination is touched, for
   credential-shaped names such as
   `.env`, `.netrc`, `.git-credentials`, `id_*`, `*.pem`, `*.key`, and
   `*.p12`, including relevant private-key header cases.
2. Require an explicit manifest entry in the `secrets` group for any such
   name; the manifest remains the authority for what is collected, and the
   filename gate rejects the same name outside that explicit group. A failed
   gate cleans or rolls back partial staging and cannot be bypassed by
   manifest exclusions, local triage, or history-scan results. Keep the
   existing history-wide deny-list scanner as a second, independent layer.
3. Acceptance: tests prove each blocked shape is rejected before commit,
   safe names remain eligible, an explicitly declared secret still passes
   through the normal scanner and verify path, and a rejected item cannot
   remain in staging, the worktree, a commit, a bundle, or any destination,
   including after partial failure. Scan names across every tree/ref that a
   bundle will contain and enforce the same gate for a direct `bundle` command;
   pre-existing historical hits require explicit migration or quarantine
   before such a bundle is allowed.

#### Phase 3 — setup doctor and stable problem contract (P1)

1. Add one read-only `setup check` doctor command that reports exactly
   `ok`, `warn`, or `fail` with actionable remediation and stable JSON
   (`schemaVersion`, ordered problem records, redacted details). Preserve the
   CLI's existing status convention: exit 0 for ok or warn, exit 2 for a
   failed check, and exit 1 for a doctor command error; the JSON level is the
   source of truth for distinguishing ok from warn.
2. Cover repository identity, destination configuration, required binaries,
   service/timer installation, lock/runtime prerequisites, and push privacy
   state without changing user data.
3. Acceptance: fixture tests cover healthy, warning, failure, and stale or
   inconclusive privacy states and assert exact `ok`/`warn`/`fail` values,
   `schemaVersion`, field types, deterministic problem ordering, exit 0/1/2
   semantics, redaction, and human-readable fixes.

#### Phase 4 — structured drift and persisted triage (P2)

1. Map the current manifest/diff results to explicit `NEW`, `MODIFIED`,
   `GONE`, `TOOBIG`, `EXCLUDED`, and `ERROR` categories without replacing
   version-coupled restore or live-reader checks.
2. Persist allow/ignore decisions separately from the declarative manifest,
   with descriptor-safe atomic locking, path plus content/manifest identity,
   reason, timestamp, and explicit expiry. Expose them consistently in CLI,
   status JSON, and the panel. Compute categories from the staging result
   across the existing `collect → diff → verify → commit` cycle; incomplete
   or ambiguous scans fail closed, and triage state must not bypass the
   non-empty-diff, secret-scan, or verify gates for commit.
3. Acceptance: tests cover category assignment, durable triage, and safe
   behavior when a scan is incomplete or ambiguous, plus descriptor-safe lock
   contention, content/manifest identity changes, expiry, and decisions that
   cannot release a secret or bypass verify. Define `TOOBIG` as the
   manifest-declared byte limit, retain the item out of bundles/destinations,
   and require the same fail-closed behavior in CLI, status JSON, and panel;
   fixtures cover changed identity, expired decisions, concurrent writers,
   and each commit gate.

#### Phase 5 — optional QML/service consolidation (P3)

Evaluate, after Phases 1–4, whether a shared `Service.qml` singleton watching
an atomic status file produced by the CLI reduces duplicated process wiring.
The producer, path, schema, ownership, retention, and atomic write contract
must be specified first; QML may only read it asynchronously through the
existing process boundary and never perform git/I/O itself. Adopt it only if
a live-panel test proves lifecycle, timeout, output-limit, and multi-monitor
behavior; otherwise keep the current implementation and document the reason.

#### Explicit non-goals and gates

- Do not import the external `allowlist.txt` or snapshot data contract.
- Do not replace the descriptor-safe lock with Bash redirection.
- Do not auto-push or change systemd scheduling as part of this plan.
- The already-pending publication of `18ffb87` in T21/T22 remains a separate
  owner decision; this plan does not silently apply a new gate to that action
  or mark it complete.
- Every implementation phase requires a failing permanent regression before
  the fix, a Herdr review round, and `./test/run.sh` before completion.
- No commit, push, or marketplace comment is authorized by this plan alone;
  publication remains a separate owner decision.

#### Plan review reconciliation (2026-09-17)

The formal Herdr review rounds `omabackup-56` and `omabackup-57` examined this
plan with `omabackup-rev-1` and `omabackup-rev-2`. Their findings were
incorporated in sequence: the first round closed the repository target, stale
probe, manifest precedence, staging boundary, doctor contract, triage
identity, and QML producer gaps; the second closed remote pinning, historical
bundle coverage, migration preflight, deterministic doctor fixtures,
`TOOBIG` limits, unresolved-security blocking, and multi-destination
aggregation. The pre-existing untracked `docs/plans/` directory was excluded
from the second review and remains outside this plan change.

After the two-round limit, `herdr-ask --reviewer scout` consultation
`omabackup-18` returned **APPROVED**: no residual P0/P1 ambiguity blocks
starting Phase 1, provided the Phase 0 reconciliation is recorded here and on
the OpenBoard. The scout's scope was design readiness only; it did not approve
implementation, publication, commit, push, or remote issue activity.

OpenBoard registration is complete in project `omabackup`: T88 records the
reviewed parent plan and is done; T89–T93 are queued as `ready` for Phases 1–5
respectively. Existing blocked publication tasks T21–T23 were preserved.

### Read-only comparison with `gladimdim/omarchy-config-sync-plugin` (2026-09-18)

The external plugin was inspected at main commit
`011d20e2f13d966a8a45bcede93727b6fa8a8558` (manifest version `1.2.24`). It is
not a competing backup engine: it is an interactive, multi-machine Omarchy
configuration synchronizer. Its data contract is a linked clone, by default
under `$XDG_DATA_HOME/omarchy-config-sync/repo` (falling back to
`~/.local/share`), or any local checkout the user links in place, with a
private GitHub repository as the recommended source of truth. OmaBackup
remains a public code plugin plus a separate private data repository, with
content-addressed bundles, coverage verification, secret-history scanning,
destination state, and version-coupled restore quarantine.

#### What the external plugin does better

- It has a clearer first-machine/next-machine workflow: `Publish this machine`
  seeds the repository and `Apply` consumes it on another host.
- Its panel exposes per-file review and selective operations: shortcut
  cherry-picking, whole-plugin selection, theme application, helper-script
  discovery, and per-file Keep local/Take repo decisions.
- It handles ordinary two-machine drift as a product feature: local-only,
  incoming, both-changed, and merge-conflict states are visible, and clean
  Git divergence is merged automatically when the clone is not dirty.
- It has strong operational bounds in the Python backend: non-interactive Git,
  timeouts, capped stdout/stderr, process-group termination, clone disk
  budgets, aggregate copy budgets, descriptor-bound source/destination paths,
  `O_NOFOLLOW`, regular-file checks, containment checks, and timestamped local
  backups before apply.
- Its portability rules are more specialized for Omarchy: machine-local
  display paths, opt-in extra machine-local paths, Hyprland local overlays,
  safe shortcut extraction, theme slug validation, and preservation of the
  sync widget when applying `shell.json`.

#### Where OmaBackup is stronger or has a different responsibility

- OmaBackup's declarative group manifest and live-reader coverage probe answer
  whether the backup still covers what the running system reads; the external
  plugin validates that a tree looks like Omarchy config but does not provide
  the same coverage contract.
- OmaBackup treats backup history as an artifact: the Git history and derived
  bundles are verified, the secret scanner checks history, and restore is
  constrained by a declared version range. The external plugin is optimized
  for applying the latest selected state and does not implement this restore
  provenance/range model.
- OmaBackup has independent `github` and `dir` destinations, per-destination
  retention/state, and a timer-driven CLI that remains useful without the bar.
  The external plugin's publish path is panel-driven and assumes the linked
  config repository is the destination.

#### Risks and gaps to avoid importing

- The external documentation tells users to keep the repository private and
  says not to put tokens, `.env` files, or private keys in it, but the inspected
  backend has no OmaBackup-equivalent history-wide secret gate. Neither
  project currently enforces GitHub visibility before pushing: OmaBackup's
  visibility/push authorization gate remains an open Phase 1 item in this
  PLAN. The external private-repository rule is guidance, not an enforced
  privacy proof.
- `cmd_publish` stages with `git add -A` and commits the clone's whole index.
  That is acceptable only if the linked clone is treated as exclusively owned
  by the plugin; it would sweep pre-staged unrelated work in a shared
  worktree. OmaBackup's scoped staging/commit discipline must remain separate.
- The backend clears `core.hooksPath` for its Git operations. This prevents a
  host hook from blocking a bar action, but it also deliberately bypasses local
  Git hooks; that tradeoff must not be copied into the public backup path
  without an explicit decision.
- The external private-repository recommendation is not an equivalent of a
  fresh remote visibility check. Its documented dependency on a private GitHub
  repository should remain a product warning unless a gate is added.

#### Mechanisms worth evaluating for OmaBackup

1. Adopt the external panel vocabulary for selected-file review and explicit
   per-file conflict decisions where it fits our manifest and restore gates.
2. Reuse its bounded subprocess/process-group pattern and aggregate byte budget
   ideas where an OmaBackup path still lacks an equivalent bound.
3. Add an optional machine-local marker concept to group metadata, but keep the
   manifest as the authority and preserve live-reader coverage reporting.
4. Treat shortcut portability analysis and helper-script discovery as a
   possible future `configs/hypr` enhancement, gated by tests that prove the
   resulting file remains loadable on the target machine.
5. Do not import its linked-clone data contract, whole-index commit behavior,
   private-repository-only assumption, or direct repo-to-machine Apply path
   without OmaBackup's staging, verification, secret, and restore gates.

The external repository declares `python3 -m unittest tests.test_config_sync -v`
as its development check. The inspection checkout contained 158 test methods,
but that count and the inspected commit are provenance from the local checkout,
not artifacts preserved in the review snapshot. A local run during this
comparison did not produce a trustworthy completion result and was stopped; no
external test result is treated as evidence. No OmaBackup code, manifest,
backup data, commit, or push changed for this comparison.

#### Review of this comparison (2026-09-18)

Herdr review round `omabackup-58` found three factual/documentation issues:
the OmaBackup visibility gate was still planned rather than implemented,
`404` was not present in the external material, and the external clone/apply
model had been described too broadly. It also requested the XDG/in-place clone
qualification and provenance for the test count. All findings were corrected
in this section.

Round `omabackup-59`, reviewed independently by `omabackup-rev-1` and
`omabackup-rev-2`, returned **APPROVE** with no remaining actionable findings.
The review covers the comparison text only; it is not a security
certification of the external plugin and does not authorize code changes,
commit, push, or issue activity.

### HANCORE request audit for current HEAD (2026-09-18)

The Marketplace issue was re-read after publishing `e47ef6a`. HANCORE's
runtime blockers are present in this commit's ancestry: distributable agent
instruction files were removed in `cd4857e`; restore byte/member/depth/time
limits and panel process/output bounds were closed through `fc9f51a`,
`e93dee3`, and `c436791`; artifact-manifest bounds, bounded push handling, and
the pinned VM ISO hash were added in `e7ea558`; and the later startup/atomic
write and lock hardening is in `ea472fa`/`18ffb87`. The current tree still has
no tracked `AGENTS.md` or `.herdr/reviewer.md`.

The remaining HANCORE request is a release-process item, not an unimplemented
runtime fix: obtain fresh exact-SHA Marketplace validation and the destructive
backup/restore audit against the current HEAD. The latest `e47ef6a` commit is
documentation-only, so its issue comment must not be represented as that fresh
validation; no HANCORE validation comment for `e47ef6a` is present yet.

### README cross-reference (2026-09-18)

The README now links to [OmaSession](https://github.com/brenoperucchi/omasession)
with the same complementary-project framing used by OmaSession's README for
OmaBackup: OmaSession restores live windows and workspaces, while OmaBackup
restores Omarchy dotfiles and configuration.

### Remote privacy gate before every GitHub push (Phase 1, T89) — 2026-09-18

Contributed by Corey Tyhurst (huey-holdings-llc), ported from the visibility
probe in his plugin and reshaped to this project's destination model.

**What changed.** `_push_github` now starts with `_push_github_gate`
(`lib/destinations.sh`). Every origin push URL that names a GitHub repository
is reduced to `OWNER/REPO` by `dest_github_slug` and looked up anonymously by
`dest_remote_visibility` at `https://api.github.com/repos/OWNER/REPO`. `200`
refuses the push, `404` lets it out, anything else skips it. The refusal is an
ordinary per-destination failure, so `cmd_push` needed no change at all (see
the review round below for `curl`): `lastError`, backoff, a non-zero `push`, `dir`
destinations unaffected, and the panel shows it through the existing
`lastError.message` path with no QML change. Nothing is persisted as an
authorization; each push asks again. `sync --commit` still never touches the
network. `manifest.json` went to `0.4.5` (historical; patch: a security gate,
no new feature). DESIGN.md §3 and the README describe the behaviour.

**Scope, and one deliberate difference from Phase 1 as written.** Item 2 of
Phase 1 says to block non-GitHub remotes by default. This change does not:
`test/destinations.test.sh` itself pushes to a local bare repository as origin
in two places, and every user with a Gitea, GitLab or local remote would stop
pushing on upgrade with no way to say "this one is fine". Blocking other hosts
needs the explicit trust record (item 2's second half) to land with it, so it
is left as the next unit, together with item 4's fingerprint-bound persisted
decision and its status fields. What IS covered from Phase 1: the anonymous
canonical probe with redirects refused (item 3), the complete push URL set
rather than the fetch URL alone (item 1), the gate living in `push` only
(item 5), and per-destination results with partial failure (item 6).

**Evidence.** Specs were written first and confirmed failing against `main`'s
`bin/` and `lib/` before any production code existed: 34 of the new
destination specs and 2 of the 3 new dependency specs failed there (the rest
pin behaviour that must not change, such as a non-GitHub origin being pushed
to unchanged, and pass on both). Two existing fixtures that push to a
github.com origin through a fake `git` gained a fake `curl`, since no spec may
reach the real network; the whole suite was also run with the container's
network disabled.

`./test/run.sh destinations` — **137 passed, 0 failed**.
`./test/run.sh deps` — **22 passed, 0 failed**.
Full suite — **1385 passed, 51 failed**, against **1340 passed, 51 failed** for
`main` in the same environment, with an identical failing set. That
environment is a network-less `archlinux:latest` container, not a live Omarchy
desktop: the 51 are the `systemd-analyze --user verify` specs (no user
manager), the headless quickshell probes, and the panel specs that depend on
them. The full suite has NOT yet been run on a real Omarchy session for this
change, and no Herdr review round has been held; both are still owed before
this is merged.

**Found along the way, not fixed here.** `collect` dies on a machine with no
foreign packages: `pacman -Qqem` exits 1 when the query matches nothing, and
`collect_generated` reads any non-zero status as failure. Reproduced in the
same container. The suite also needs a `hostname` binary (seven more specs fail
without `inetutils`), although the tool itself does not.

#### Review round on PR #1 (2026-09-19)

Breno's formal review of `b6f0eb9` confirmed the ordinary GitHub URL path, the
redirect/proxy/authentication controls, per-destination failure handling and
the reported test results, and returned three findings. All three were
verified against the code before being accepted, and all three were right.

1. **Remote spellings that bypassed the probe.** `dest_github_slug` still
   listed the schemes it knew, so `https::https://github.com/o/r` and a
   percent-encoded host (`https://%67ithub.com/o/r`, which curl and git both
   decode to github.com) returned "not GitHub" and were pushed to unasked.
   Checking the reviewers' two cases turned up more of the same family:
   `git+ssh://`, `ssh+git://` and an upper-case scheme. The scheme is no longer
   consulted; whatever precedes `://`, the host decides. A transport-helper
   prefix is stripped and its address parsed like any other. What cannot be
   read is refused closed (status 2): a `%` anywhere in the host, and a helper
   whose address is not a URL (`ext::...`). A `%` is refused rather than
   decoded on purpose, so there is no second decoder that has to agree with
   git's byte for byte.
2. **A 404 from a curl that exited non-zero was read as permission.** The
   first version ignored curl's exit status to avoid the `000000`
   concatenation trap. Both are consulted now and kept apart: the text is
   validated on its own, the status comes from `$?`, and any non-zero exit is
   inconclusive whatever was printed. The detail reads `HTTP 404, curl exit 18`
   so a 404 in the log is not misread.
3. **`curl` in `cmd_push`'s `require_tools` blocked `dir`-only machines.** It is
   looked for inside `_push_github_gate` instead, at the moment there is a
   GitHub repository to ask about. Without it the github destination fails on
   its own and names `pacman -S curl`; `dir` destinations and non-GitHub
   origins never need it. `bin/omabackup` is byte-identical to `main` again.

Regressions were written first and confirmed failing against `b6f0eb9`: 10 new
destination specs and 2 new dependency specs failed there.

`./test/run.sh destinations` — **148 passed, 0 failed**.
`./test/run.sh deps` — **24 passed, 0 failed**.
Full suite — **1398 passed, 51 failed**, the same failing set as `main`'s
**1340 passed, 51 failed** in the same network-less Arch container. Still not
run on a live Omarchy session.

#### Marketplace release `0.4.6` (2026-09-20)

The post-merge tree is released as `0.4.6`. It includes the remote privacy
gate and its follow-up rejection of every `ext::` transport before probing or
pushing (`51bca0b` is the merge base; `717a6c9` is the transport-helper fix),
plus the test-runtime correction that makes the real `systemd-analyze --user`
checks work in the isolated suite. The complete suite passes **1450/0**.

This is a patch-numbered security-hardening update. A GitHub repository that
is publicly readable is now refused as a backup destination; the marketplace
revalidation request must mention that behavior before users upgrade. The
exact release source SHA is recorded in the follow-up comment on marketplace
issue `#3968` after this commit is pushed.

#### Changelog and GitHub Release `v0.4.6` (2026-09-20)

`CHANGELOG.md` now exists at the repository root and records every published
manifest version from `0.1.0` through `0.4.6`. The README gained a short
`## Changelog` section linking to it, immediately before `## Related projects`;
no release notes were inlined into the README.

The `0.4.6` entry leads with the behaviour change rather than the version
number: a publicly readable GitHub repository is refused as a backup
destination, so a user whose backup repository is public loses `push` on
upgrade until it is made private or `OMABACKUP_REPO` is repointed. The entry
also records the complete pushurl set being probed, the closed remote
spellings (scheme no longer consulted, `%` in a host refused rather than
decoded), the `ext::` rejection in both its SSH-shaped and URL-shaped forms,
the separated curl text/exit-status validation, `curl` moving out of `push`'s
up-front `require_tools`, and the temporary `XDG_RUNTIME_DIR` correction in the
installation specs. Corey Tyhurst (`@coreytyhurst`) is credited for PR #1.

The annotated tag `v0.4.6` deliberately points at
`ea45c165862d4315f1c23502492e1886cb1f98e5`, the exact source SHA submitted to
marketplace issue `#7773`, not at the later documentation commit. The GitHub
Release is published from that tag; its notes carry the same content as the
changelog entry and link to `CHANGELOG.md` on `main` by absolute URL, because
the changelog does not exist in the tagged tree. This is the project's first
tag and first release — none existed before.

The documentation commit is `c1366b4`, pushed to `origin/main`. The complete
suite was run on that tree before the commit and reports **1450 passed, 0
failed**, matching the release commit. The work was done in a throwaway
worktree detached at `ea45c16`; the main checkout's pre-existing uncommitted
`docs/PLAN.md` changes and untracked `docs/plans/` were left untouched, and
this section is therefore absent from that working copy.

### `collect` no longer aborts on a machine with no foreign packages (2026-09-20)

Contributed by Corey Tyhurst. First reported at the end of PR #1.

**The bug.** `collect_generated` refuses when any of its three pacman queries
exits non-zero, which is right for `-Qqe` and `-Qqen` and wrong for `-Qqem`:
pacman exits 1 when a filter matches nothing, with nothing on stdout or
stderr. A machine with no AUR package (a fresh Omarchy install, the Arch
container the suite is trialled in) therefore could not `collect` at all, and
with it could not `sync`. Measured on pacman 7.1.0: an empty match is
`rc=1, stdout 0 bytes, stderr 0 bytes`; a database path it cannot resolve is
also `rc=1`, with an `error:` line on stderr. The status alone does not
separate them.

**The fix.** Tolerating exit 1 would reopen the hole the refusal exists to
close (a failing pacman staging an empty list that `sync --commit` then
publishes over a real one). Instead the foreign query runs last and an empty
answer has to be confirmed: status exactly 1, nothing written, and the
explicit and native lists just staged identical, since foreign is explicit
minus native by definition. Anything else is refused as before and the file
removed. A package installed between the queries makes the lists disagree and
is refused; the next run passes. The comparison is done in bash, so `collect`
still requires only jq, git and rsync. stderr is deliberately not consulted:
pacman's `error:` prefix is localized.

**The empty list is staged, not skipped.** `publish_staging` never deletes, so
a machine that removes its last AUR package needs an empty `lists/pkgs-aur.txt`
to replace the stale one in the repository.

**Specs.** Seven in `test/collect.test.sh`, written first. Three describe the
bug and fail on `main`; four are controls that pass on `main` and must keep
passing (the lists disagree, status 2, a partial listing, no file left
behind). The existing "collect refuses when a generator's own command fails"
pair is unchanged and still passes: `-Qqe` fails first there.

`./test/run.sh collect` -- **54 passed, 0 failed**. Full suite in a
network-less Arch container -- **1455 passed, 2 failed**, against `main`'s
**1445 passed, 5 failed** at `ba59b3f` in the same container. The failing set
is `main`'s minus three specs in `coverage.test.sh` that run the real pacman
and hit this bug wherever no foreign package is installed. The two that remain
are container-only: the title-row eliding probe (no display fonts) and the VM
preflight spec (no QEMU). Not run on a live Omarchy session.

No version bump and no `CHANGELOG.md` entry in this change: both are left to
the release commit.

#### Review of PR #2: the voucher needed the diagnostics (2026-09-22)

Corey's fix was right about the bug and right to refuse a bare `exit 1`, but
the voucher it leaned on -- explicit and native being identical proves nothing
is foreign -- cannot see what the queries dropped. `local_db_populate` logs
`error: invalid name for database entry ...` and **continues** when an entry
fails to parse, and the query still exits 0. All three lists lose the same
package at once, so the two survivors agree and `-Qqem` comes back empty with
status 1: every condition of the exception held and collect published an empty
`pkgs-aur.txt` over the real one. On `main` that same state aborted, so the PR
converted a refusal into a silent wrong publication.

Reproduced on pacman 7.1.0 against an isolated `--dbpath` copy of this
machine's local database (nothing on the system touched): with the directories
of all 37 foreign packages renamed to invalid names, `-Qqe` and `-Qqen` both
returned 319 names, byte-identical, status 0, and `-Qqem` returned status 1
with no output and 2838 bytes of `error:` lines on stderr.

**Why "require empty stderr" was rejected.** It was the obvious remedy and it
costs too much. Measured on the same isolated copy: a machine whose
`pacman.conf` names a repo it has never synced emits a 77-byte
`warning: database file for 'multilib' does not exist` on all three queries
while `-Qqe` and `-Qqen` still return 0 and identical and `-Qqem` returns 1
empty. An emptiness test refuses that machine -- which is this bug over again.
The `omabackup-66` reviewer who proposed it had not measured the case, and the
`omabackup-23` scout argued the case aborts earlier at `-Qqen`; direct
measurement shows both first queries exit 0 there, so collect does reach the
gate. Only the no-sync-database-at-all case dies at `-Qqen`.

**The fix.** The three queries run as
`LC_ALL=C LANGUAGE= pacman --color never`, their stderr is captured separately
from their status, and an `error:`-prefixed line from any of them withdraws
the empty-foreign exception. `warning:` does not. Only the class is read;
nothing after the prefix is parsed. The locale is pinned because `error: ` is
a translated string -- `msgunfmt` on the installed catalogs gives `Fehler: `
and `erro: `. Measured in review: an environment that merely sets
`LANGUAGE=pt_BR`, with no pinning, makes pacman print `erro: `, which this
test would not recognise -- so the exception would be granted over a corrupt
database on a large share of this plugin's audience. `LC_ALL=C` is what closes
that; gettext ignores `LANGUAGE` under the C locale, so clearing it as well is
cheap belt-and-braces rather than a second requirement. `--color never` is the
same kind of insurance: pacman does not colour when stderr is not a tty, but
`color = always` in `pacman.conf` makes it. The two corresponding mutants
therefore measure the stub's stricter rule as much as the system's; the
pinning they guard is real either way.

**Specs.** Eight added to `test/collect.test.sh` on top of Corey's seven. Four
failed against his tree and pass now: the corruption case, its staged-file
assertion, and an `error:` on the explicit or the native query alone. Four are
controls that already passed and must keep passing: the benign `warning:`
machine still collects and still stages an empty list, and the `-Qqen` mirror
of the exception is refused -- the tripwire for the day someone tidies the
asymmetry away, since with no sync database explicit and foreign come out
identical and a symmetric fix would stage an empty native list beside a
foreign list holding the whole system.

Three mutants confirm the specs are load-bearing, each caught: dropping
`LC_ALL=C LANGUAGE=` (4 failures), dropping `--color never` (4), and narrowing
the veto to the foreign query's own diagnostics (2). Corey's `_nofo_home` stub
now finds the query flag by scanning rather than by position, since it is no
longer `$1`.

`./test/run.sh collect` -- **62 passed, 0 failed**. Full suite on a real
Omarchy session -- **1465 passed, 0 failed**. The real invocation was checked
on this machine: all three queries return 0 with no diagnostics.

**Known gap, deliberately not closed here.** An `error:` with status 0 and a
non-empty foreign list still publishes short lists, because the veto sits
inside the empty-foreign exception rather than across the generator. That hole
predates PR #2 and is not a regression it introduced; closing it changes when
collect refuses on machines this PR never touched, and belongs to its own unit
with its own specs.

#### Marketplace release `0.4.7` (2026-09-26)

PR #2 merged as `1d440bf` (merge commit, pinned to the reviewed head
`fa8c178`). Corey confirmed the locale and colour measurements on his machine
and offered to take the known gap (an `error:` at status 0 with a non-empty
foreign list) as his next PR; the offer was accepted in the merge comment. The
release commit `b4f49ce` bumps `manifest.json` to `0.4.7` and adds the
`CHANGELOG.md` entry; the full suite passed **1465/0** on it. The annotated tag
`v0.4.7` and the GitHub Release point at `b4f49ce`. The 0.4.7 changelog entry
and the PR #2 description and merge comment were rewritten for plain prose
(no dashes or decorative bold); no facts changed. The original PR description
is not kept in the repository.

**Marketplace.** Issue `#7773` (the 0.4.6 update request, target `ea45c16`)
was still open with `validated`, `security-review-required` and
`plugin-update` labels, so 0.4.6 was never published. Instead of opening a
second request for a neighbouring commit, a comment on `#7773` asks the
maintainers to move the target to
`b4f49ce7686cb85b8dbde07a69a50c1db1ca2127`, links the release and the
`v0.4.6...v0.4.7` diff, and offers to open a new issue if they prefer. The
issue form itself still names `ea45c16`; only the bot or a maintainer can
change the target.

**Next.**
1. Watch `#7773` for the maintainers' answer; open `[Verify]: OmaBackup 0.4.7`
   in the same format if they ask for a new issue.
2. Corey's follow-up PR for the known gap: the `error:` veto currently sits
   inside the empty-foreign exception, not across the whole `packages`
   generator.
3. The main checkout at `~/Devs/omabackup` is still at `56785dc` with the
   pre-existing uncommitted `docs/PLAN.md` edits and untracked `docs/plans/`.
   It needs a manual reconcile with `origin/main` before any work is done
   there; nothing was merged into it automatically.

### `sync` scans staging with the deny-list before publishing (2026-09-25)

Contributed by Corey Tyhurst. Sits under Phase 2's first sentence, "a
fail-closed gate before staging is published to the backup worktree", though it
is the existing content scanner moved earlier, not the filename gate itself.

**The gap.** `scan_files` ran only from `build_bundle`, and `report_secrets`
only from `cmd_push`. `cmd_sync` collected, published and committed with no
scan in between. `omabackup-sync.timer` runs `sync --commit` every fifteen
minutes, so a private key in a collected directory reached the dotfiles
worktree and local history on the next tick; the hourly push then refused it
and told the user to rewrite that history.

**The change.** In `cmd_sync`, after `cmd_collect` and before
`tracked_path_map`: `assert_deny_understood`, then `scan_files "$STAGING"`.
A hit prints the scanner's lines and refuses; a scan that cannot run refuses
too. Both refusals clear staging through a small `_discard_staging` helper
that checks nothing is left inside, the same measure `cmd_collect` uses at its
top. The gate is before publish, not before commit, because a plain `sync`
publishes as well. Same deny-list, same patterns as push, so nothing changes in
what is accepted, only where it is refused.

**Specs.** Eight in `test/sync.test.sh`, written first: refusal, no commit,
nothing in the worktree, staging cleared, the scanner's `id<TAB>path` line in
the output, a PATH-shim `grep` exiting 2 refuses rather than passing, nothing
published from that unscanned staging, and a clean-staging control. Seven fail
against `main`'s code; the control passes on both.

`./test/run.sh sync` -- **40 passed, 0 failed**. Full suite in a network-less
Arch container -- **1453 passed, 5 failed**, against `main`'s
**1445 passed, 5 failed** at `ba59b3f`. The failing set is identical to main's: the three coverage.test.sh specs that hit the pacman -Qqem bug #2 fixes, the title-row eliding probe (no display fonts) and the VM preflight (no QEMU). Run on a live
Omarchy session during review, after merging `main` into the branch (only `docs/PLAN.md`
conflicted): **1473 passed, 0 failed**.

**Review round `omabackup-73`, both REQUEST_CHANGES.** Both reviewers: the
refusal printed `scan_files`' own report, which carries the matched line, so a
token went to the journal on every timer tick; and `assert_deny_understood`
exits through `die`, so an unreadable deny-list left the unscanned staging on
disk and said "refusing to push" from `sync`. rev-1: `scan_files` always
skipped files named `repo.bundle`, an exception that only makes sense for the
artefact's own packfile; under a UTF-8 locale a byte that is not valid UTF-8
right before a token hides it from GNU grep reading a file and from bash's
`=~` in `_still_matches`; and `_discard_staging` ignored `find`'s status.
rev-2: the refusal did not say how to get out of it, now that a hit stops the
whole local backup.

The locale finding reaches past this PR. Measured on this machine: with the
byte `0xff` before a GitHub token, `scan_files` and the shipped push scan
(`scan_secrets`) both find it under `LC_ALL=C` and report clean under
`C.UTF-8`, and the systemd user manager runs with `LANG=en_US.UTF-8`, so the
push gate released in 0.4.6 and 0.4.7 was exposed on the timer. Fixed here too.

**Fixes, made on this branch by the maintainer.** `scan_files` and
`scan_secrets` pin `LC_ALL=C`, which covers grep and `_still_matches`.
`scan_files` takes the basenames to skip from its caller: the bundle passes
`repo.bundle`, sync passes nothing. It reports `rule<TAB>path:line`, never the
line, and judges file names first: a name that matches refuses on its own and
is never printed, not even for a hit on that file's content.
`assert_deny_understood` takes the verb for its messages (default `push`); sync
runs it in a subshell with `publish` and clears staging when it fails.
`_discard_staging` accepts a staging that is gone, and otherwise requires
`find` to succeed and list nothing. The refusal says how to get out of it.

Specs: eleven, every new one failing before (the UTF-8 cases for both
scanners, the line not printed, `repo.bundle`, and in `sync` the line and the
name not printed, the exit advice, a missing deny-list clearing staging and not
saying push). Three existing specs asserted the matched key in the scanner's
output; they now assert the rule and the file. The `_discard_staging` status
fix has no spec: making `rm` and `find` both fail under the CLI would also
break the collect that runs before it. Mutants: no locale pin in each scanner,
`repo.bundle` always skipped, validator outside the subshell.

**Verification round `omabackup-75`.** Both reviewers confirmed the #4 fix
and, on #3, the locale pin, the `repo.bundle` option, the validator subshell
and the `_discard_staging` behaviour. Both found that the new names pass
called `_still_matches` once per file per pattern, about 18 grep processes per
file: on the real 669-entry staging the scan went from 0.03 s to 11.4 s, and
from about 2,500 files it alone would exceed the panel's 45 s busy timeout.
rev-1 also found that a grep error printed the path of a file the scan had
hidden, and that control bytes in a name reached the output raw. rev-2 found
that symlinks escaped the names pass and their target text was read by no
part of the scan, although git commits both; and that a hidden name gave no
hint where to look. rev-1 showed how to give `_discard_staging` its spec.

**Fix.** The names pass lists files and symlinks once with `find -printf
'%P\0'` and runs one `grep -z -n` per pattern over the whole list; only
candidates reach `_still_matches`. Symlink targets are judged the same way and
never printed. The content grep's stderr is dropped, its status kept and
reported without a path. Printed paths show control bytes as `?`, and a hidden
name says the directory it is in when that directory is clean. The
`_discard_staging` spec extracts the real function and uses PATH shims for
`rm` and `find`; it fails on the helper before review and passes now. The
names list lived in three `mktemp` files (mode 600) removed at the end of the
scan; a signal mid-scan can leave them in `$TMPDIR` (round 76 below moved them
into one private directory).

Specs: eight new in `test/secrets.test.sh` and two in `test/sync.test.sh`,
every one failing before its fix; the grep count for 300 clean files is the
regression for the cost. The existing newline-name spec now expects `a?b.txt`.
Measured on the real staging: 0.03 s before #3, 11.40 s at `c4d22f1`, 0.05 s
now.

**Round omabackup-76 (verification of `ab3d67e`).** Both closed every round-75
finding. rev-1 requested changes over one new P1: the grep hits of the names
pass hold the full name or target that matched, and they went to
`"$names.hits"`, a fourth file made by a plain redirect, so 0644 under umask
022 in a shared `/tmp`. rev-2 approved with three P3, one the same file seen
from the other side: a redirect that cannot open its target exits 1, grep's
"no match", so a pre-created `.hits` turned a token in a name into rc 0 (sync
still refused, only because the bash error text made the output non-empty).
The other two: the prefilter grep read raw names while `_still_matches` reads
them with newlines as spaces, so a key header split by a newline in a name or
target was no longer caught; and the directory hint, cut at the last `/`,
printed the first part of a `generic-assigned-secret` value that crosses a
`/`.

**Fix.** Every temporary of the names pass lives in one `mktemp -d` directory
(0700), the hits file is created up front and a failed write refuses. grep
reads a copy of the lists with newlines as spaces, the same text
`_still_matches` judges. `_scan_dir_hint` cuts the path before the first match
of any pattern, then at the last `/`, and gives no hint when grep cannot
answer. Six new specs, five failing on `ab3d67e` (hits readable by others,
unwritable temporaries called clean, newline-split header in a name and in a
target, hint carrying part of the value) and one for an empty `$TMPDIR` after
the scan. The signal case is still open and goes with PR zero.

Round omabackup-77 verified those fixes uncommitted: both approved, every
round-76 finding closed. rev-2 added an optional P3, fixed here: with the match
in the first directory nothing was left before a `/`, and the hint said "at
the top" for a file two levels down. "at the top" now depends only on the path
having no `/`; a cut that leaves no directory gives no hint. Two specs, the
first failing before the fix.

### The `error:` veto covers every package list (2026-09-27)

Contributed by Corey Tyhurst. The known gap named in the 0.4.7 changelog and
in item 2 of the "Next" list above; asked for in the PR #2 merge comment.

**The gap.** The `error:` test lived inside the empty-foreign exception, so it
only ran when `-Qqem` exited 1. pacman drops an entry it cannot parse from
every query and carries on at status 0. A corrupted native entry therefore
leaves `-Qqe` and `-Qqen` short while `-Qqem` still lists the real foreign
packages at status 0; no status is non-zero, the exception is never reached,
and three short lists are staged and published.

**The change.** The veto runs once, over the concatenated diagnostics of all
three queries, before any status is judged. An `error:` from any query removes
all three lists and refuses; `warning:` still passes. The clause inside the
exception is gone, since the check above has already refused what it covered.
The refusal takes all three files: pacman said the read was incomplete, so no
member is worth keeping. On the existing corrupted-database case this now
removes the explicit and native lists too, which the generator's opening
comment promised.

**Specs.** Five new in `test/collect.test.sh`, on the existing `_diag_home`
stub: an error at status 0 on the explicit, the native or the foreign query
with a non-empty foreign list refuses and leaves no list staged; a warning on
all three with a foreign package present still collects all three (control);
the corrupted-database case also loses its explicit and native lists. Five
fail against `main`'s code; the control passes on both. `main`'s code is the
mutant that keeps the check inside the exception.

`./test/run.sh collect` -- **69 passed, 0 failed**. Full suite in a
network-less Arch container -- **1470 passed, 2 failed**, against `main`'s
**1463 passed, 2 failed** at `d2f22b3`. The failing set is identical to main's: the title-row eliding probe (no display fonts) and the VM preflight (no QEMU); the three coverage.test.sh specs that failed at ba59b3f pass now that #2 is merged. Run on a live Omarchy session during review: **1472 passed, 0 failed**.

**Review round `omabackup-72`.** rev-1 approved. rev-2 measured, on pacman 7.1.0,
that some `error:` lines describe the configuration rather than the database:
a repo section named twice in `pacman.conf` (an `Include` repeating `[core]`)
makes every query print `could not register 'core' database (database already
registered)` at status 0 while all three lists come out byte-identical to the
normal ones. 0.4.7 collected such a machine when it had foreign packages; with
this change collect refuses on it, for every group, until `pacman.conf` is
fixed. Breno chose to keep the refusal (option 1): only the class of the line
is judged, and an exception for that string would tie the gate to pacman's
wording. The refusal now shows pacman's first `error:` line, clipped to 200
characters and stripped of control bytes, so the user can find the cause. Spec
DG10 (configuration error on all three, foreign present): the message check
failed before, passes now. The release notes must say collect can refuse cases
0.4.7 accepted. rev-2's other P3 (a refusal by status still leaves sibling
lists staged) predates this change and stays open. `collect` 72/0.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

Follow-up review: `push` and `remote accept` require a complete read of
origin's fetch and push URLs. The push trust and GitHub visibility checks use
the same URLs for each decision. `status` reports an origin it cannot read as
unreadable. Git still resolves `origin` when the transport starts. Local
paths, including mounted filesystems, keep the same policy as `dir`.

Review rounds `omabackup-124` and `125` (2026-12-30): the host was lowercased
and its root dot dropped before the trust comparison, so an accept for `nas`
also covered `NAS` and `nas.`, which SSH can send elsewhere. The record now
keeps the host as written and only GitHub detection ignores both. An alias with
`_` can be accepted. Full suite **1952 passed, 0 failed**. Open for the next
change: backoff after accept, the unreadable-record message, a token in a query
string, `LC_ALL` in `dest_github_slug`, and a release note that a non-GitHub
origin needs `remote accept`. Also open, same as on `main`: an SSH alias for
`github.com.` is judged by the public GitHub repository of the same name.

Follow-up review: age 1.3 supports post-quantum keys through `age-keygen -pq`,
and 1.4 generates them by default. The vault suite exercises classic keys on
older versions and adds the hybrid cases when `age-keygen` supports them.

### Secret scan before the commit, not only before the push (2026-09-30)

Prerequisite for the three new default groups (`audio`, systemd unit content,
`agents`) agreed in the `omabackup-24` design consultation. Both consultants
converged on the same blocker: the deny-list ran only in `cmd_push`, and push
runs after `sync --commit` has already committed. A token that reached a
collected file was therefore never refused. It was committed, and from then on
the history-wide scan blocked every push until the repository was rewritten.
That is why `agents` and unit content cannot be enabled by default yet.

**Review round `omabackup-68` rejected the first version**, and both reviewers
reached the same root cause independently: it grepped the worktree while
`git commit -- paths` recorded the worktree a moment later, so what was
scanned and what was committed diverged. The consequence rev-2 measured was
the worst: grep follows a symlink named on its command line and exits 2 on one
that dangles, and Omarchy's own `~/.config/nvim/lua/plugins/theme.lua` is a
relative link that dangles once published. Every fresh install would have been
refused on its first commit, forever, with a message naming no file. The same
divergence let a clean filter (git-crypt) refuse bytes that are never stored,
let a write between scan and commit go in unscanned, and let a collected file
named `repo.bundle` skip the scan through grep's `--exclude`. rev-1 also found
an unchecked change-list status (a failed `git diff` meant "nothing to scan"),
a rollback that reset the user's own staging to HEAD, and, with rev-2, the
matched line (token included) printed to stderr -- which the timer sends to
the journal.

**The fix builds the commit in a candidate index of its own.** `cmd_sync`
creates it under the git directory, reads HEAD into it (or the empty tree),
adds `written[]`, lists the changed paths with the status checked, and runs
the new `scan_index` over those blobs with `git grep --cached`. Only a clean
scan commits, and it commits that same index with no pathspec, so the tree
recorded is the tree scanned. The user's index is never touched on refusal;
after a commit it is refreshed for the backed-up paths, with a warning if that
fails. A refusal names the rule, the path and the line number, never the line.
`scan_files` is back to its original form; the artefact path is unchanged.

Specs in `test/sync.test.sh`: the original five, plus twelve that failed
against the first version -- the Omarchy-style relative link and a dangling
link commit, a link to a file holding a token commits and never prints it, a
write between scan and commit never reaches history, an unlistable change set
refuses, `repo.bundle` is scanned, content a clean filter removes commits, the
refusal never prints the token, and the user's own staging survives a refusal.
Mutants caught: committing with a pathspec again (18 failures) and dropping the
change-list status check (2). `./test/run.sh sync` 57/0; full suite
**1490/0**.

Checked against the real home as well: a `sync --commit` from this branch into
a throwaway clone of `omarchy-personal`, with the real deny-list, after
removing the clone's versioned symlinks. The Omarchy theme and background links
were recommitted, no temporary index was left behind and `git status` was
clean. (The clone's two `configs/elephant/menus/*.lua` links were not
recommitted because `~/.config/elephant/menus` no longer exists and no group
collects it; they date from the repository's initial commit in April.)

**Review round `omabackup-69` found the candidate index was right but the
reading of it was not.** `git grep --cached` still judged something other than
the committed blob, in five ways: it honours `color.ui`/`color.grep=always`
even into a pipe, and the escape right before a match left the second regex
pass no word boundary, so a token was committed (rev-2, and rev-1 for the
column/colour class); it skips symlink entries, whose link text git stores as
a blob (rev-1); it reads through `git replace` (rev-1); and bash drops a NUL
when reading a line back, so a token right after one lost its boundary (rev-1).
Both reviewers also found that hooks run after the scan with `GIT_INDEX_FILE`
set and git re-reads the index after `pre-commit`, that a signal left the
temporary files (with scanned bytes) behind, and rev-1 that the recovery
advice reset the whole index. rev-2 found the colour bypass in the
**existing** push gate too: with `color.ui=always`, `report_secrets` called a
history holding a GitHub token clean, and only the bundle's filesystem scan
stood in the way -- which covers `dir` destinations, not `github`. rev-2 also
reported a pre-existing glob-pathspec issue: a published `a[1].txt` swept a
draft `a1.txt` into the commit.

**Fix.** `scan_index` no longer asks git to grep. It lists the candidate with
`ls-files -s -z`, reads each regular or symlink blob by object id with
`GIT_NO_REPLACE_OBJECTS=1`, turns NULs into newlines, and greps the bytes with
GNU grep `--color=never` (one case-insensitive prefilter pass per file, exact
passes only on files that hit). The commit runs with
`-c core.hooksPath=/dev/null --no-verify`, so no hook can change the index or
the message after the scan; hand-made commits keep their hooks. Every git call
that takes `written[]` uses literal pathspecs. The temporary directory is
registered in `_SYNC_TMPDIR` and removed by the global EXIT trap, which every
signal handler ends in; it only ever holds fixed file names. The recovery
advice now prints a reset limited to the backed-up paths, shell-quoted.
`scan_secrets` passes `--no-color --no-column` to its `git grep`.

The existing spec "a git commit that fails is not announced as committed"
injected the failure with a `pre-commit` hook. Hooks are now off for the
backup commit by design, so the injection moved to a git shim that refuses
`commit`; the assertion is unchanged. A user who relied on a hook to veto
backup commits loses that, deliberately.

Specs: three in `test/secrets.test.sh` (the history scan with `color.ui`,
`color.grep` and `grep.column`; the two colour cases failed before) and eleven
in `test/sync.test.sh` (hooks, symlink text, NUL, the three display settings,
`git replace`, glob name, recovery advice, and an interrupted sync leaving no
temporary files); nine failed before. Four mutants are caught, one per new
defence: hooks back on, no NUL translation, replacements honoured, EXIT trap
without cleanup. `sync` 67/0, `secrets` 106/0, full suite **1503/0**.

Checked on the real home again, into a throwaway clone of `omarchy-personal`
with `configs/` and `state/` removed to simulate a first full sync: 553 files
committed, both Omarchy symlinks included, no temporary directory left, clean
status. The same sync took 7.7 s on this branch against 6.5 s on `main`;
ordinary syncs only scan the few files that changed.

**Review round `omabackup-70`, the last correction round, found five more.**
rev-1: a merge, cherry-pick, revert or rebase the user is resolving lives in
the git directory, so a commit built from HEAD would move HEAD under it (git
itself refused `commit -- paths` there); under `-i` a negated class such as
`[^A]` also excludes `a`, so the single case-insensitive prefilter could skip a
case-sensitive rule's hit. Both: turning NULs into newlines hid a
`generic-assigned-secret` value with a NUL inside it, which the push scan
(which drops NULs) does see -- a commit accepted here would block push for
good. rev-2: git 2.55 runs hooks defined in config (`hook.<name>.event`), which
neither an empty hooks path nor `--no-verify` silences, so a
`prepare-commit-msg` could put a token into the message after the scan or fail
and stop every backup. rev-2 also noted, pre-existing and out of scope, that
`report_secrets` and the bundle scan still print the matched line.

My own spec for the config hook first passed against the unfixed code; the
hook command I wrote did not reach the message file. With `>>"$1"` it injects
even with `core.hooksPath=/dev/null --no-verify`, as rev-2 had measured.

**Fix.** `sync --commit` refuses before publishing, and again right before
committing, while any of `MERGE_HEAD`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`,
`rebase-merge` or `rebase-apply` exists. The commit is plumbing:
`write-tree` of the candidate, `commit-tree` with the tool's message (and `-S`
when `commit.gpgSign` is true, as `git commit` did), `update-ref` with the old
HEAD as compare-and-swap. No hook of any origin runs. A blob holding NULs is
scanned twice, NULs deleted (exactly the push scan's text, so the pre-commit
scan is a superset of it) and NULs as line breaks (a token right after a NUL
keeps its boundary); a hit in either refuses. The prefilter runs one pass per
case group.

Specs: seven, all failing before (merge, its untouched state, cherry-pick,
NUL inside a value, case-sensitive rule behind the prefilter, config hook in
the message, failing config hook). The existing commit-failure spec's shim now
refuses `commit-tree` as well. Five mutants caught: only-deleted NULs, only
line-broken NULs, a single `-i` prefilter, no merge guard, `git commit` back.
`sync` 74/0, full suite **1510/0**. Real home into a throwaway clone, first
full sync: 553 files, both Omarchy links, correct parent and reflog entry, no
temporary files, clean status; 9.6 s against 6.5 s on `main`, in that worst
case only.

**Found while writing the scout question, after the last round.** The push
scan reads every path name in history, not only contents, so a collected file
whose NAME holds a token passed the content-only pre-commit scan, was
committed, and would then block push for good -- breaking the PR's own
invariant that the pre-commit scan is a superset of the push scan. `scan_index`
now runs the patterns over the changed paths as well and reports a hit as the
rule plus the path's position, never the name. The `git status` list that
`sync --commit` prints before committing also named the file, so with
`--commit` it is now printed only after the scan passes; review mode without
`--commit` is unchanged. Two specs (refused; the name not printed), both
failing before; a mutant without the name scan is caught. Full suite
**1512/0**.

The scout's third analysis could not be dispatched: `herdr-ask` refused
because `omabackup-scout` reported `agent_status: unknown`, with a stray
letter in its compose box. Nothing was sent to the pane.

**Scout analysis `omabackup-25` (third analysis) held the merge with four
gaps and one contract question; Breno approved both the fixes and an extra
review round on 2026-10-06, and chose to document the concurrency premise.**

- **A, commit metadata.** The push scan reads raw commit objects; a token in
  `user.name` or `GIT_AUTHOR_NAME` passed every blob check and commit-tree wrote
  it into the header. `scan_commit_object` now scans the built commit, read with
  replacements off, before any ref moves; a refused object stays unreferenced.
- **B, late base.** The candidate was built from one HEAD but the parent and
  the compare-and-swap re-read HEAD at the end, so a commit the user made during
  the scan became the parent of a tree built from the earlier HEAD -- the
  backup silently reverted their change. The base OID and the branch are now
  captured once, before the candidate, and used for the tree, the comparison,
  the parent and the swap; `update-ref` targets that branch explicitly, and a
  branch switch refuses. Replacements are off for the whole chain, since a
  replaced base commit would change the inherited tree.
- **C, reference-transaction.** `update-ref` runs that hook, from a file or
  config; it is switched off for this one call with
  `-c hook.reference-transaction.enabled=false -c core.hooksPath=/dev/null`
  (verified on git 2.55: without them both hooks run and abort; with them none
  runs).
- **D, path in a content hit.** A content hit or a read error printed the path,
  and the path can be the secret. Names are now judged first, and any path
  whose name hits is reported only by its position; a newline inside a name
  becomes a space in the names list so positions stay aligned.
- **Concurrency premise (Breno's choice).** sync assumes no git operation
  starts in the repository during its last seconds. A HEAD or branch that moves
  is caught by the fixed base and the swap; an operation that begins after the
  last check without moving HEAD is not. Recorded in the code.

The scanner was refactored so the index and the commit object share one
pattern loader (`_scan_load_patterns`) and one byte judge (`_scan_bytes`).
Hits now read `<rule> <label>, line <n>`; the one spec that asserted the old
`path:line` form was updated to the new form, same intent.

Specs: seven, six failing before (author/committer, a commit during the sync,
a branch switch, a replaced base, reference-transaction file and config hooks,
name plus content). Four mutants caught, one per gap. `sync` 84/0, full suite
**1520/0**. Real home into a throwaway clone, first full sync: 562 files, both
Omarchy links, parent equal to the captured base, branch `main`, reflog entry,
no temporary files, clean status; 10.9 s in that worst case.

**Extra review round `omabackup-71` (authorized by Breno), both
REQUEST_CHANGES, converging.** rev-2's blocking finding: `post-index-change`
hooks (from a file or from config) and `core.fsmonitor` run while the
candidate is BUILT, inherit `GIT_INDEX_FILE`, and could add an entry outside
`written[]`; the scan listed only `written[]` but `write-tree` wrote the whole
index, so a token reached history (reproduced for all three). rev-2 was stuck
on a permission dialog for its own probe script during the round and wrote
its verdict after it timed out; the exec reproduced the same class
independently from the probe visible in the pane. Both reviewers also found
that directory names were not judged (the push scan reads tree names; a
custom rule anchored on a directory slipped through) and that the
`repo-ignored` coverage warning printed a file name before any scan. rev-1:
`commit-tree` errors can print the identity. rev-2 (P3): the commit-object
block did not tell "matched" from "could not scan", and every `update-ref`
failure read "HEAD moved".

**Fix.** The tree is written right after the candidate is built, and
everything after works on that object: the change list comes from
`diff-tree` between the base and the tree, with no pathspec; `scan_tree`
(replacing `scan_index`) lists the tree with `ls-tree` and judges file names,
every directory above them, and the blobs; `commit-tree` commits that tree.
The commit is refused when any path that changes was not written by this run,
clean or not -- the defence that does not depend on switching each hook off.
Hooks and fsmonitor are switched off for every git call of the chain as well.
Directory hits mark every path below them as secret for reporting. The
ignored-file warning gives a count and the `git status --ignored` command, no
name. `commit-tree` stderr goes to a temporary file and a fixed message is
printed. The two messages now say what happened.

**Found by the exec while doing it.** `(( ${#dirs[@]} )) && printf` returned 1
with no directory at all, so a root-level-only change read as a scan that could
not run; `sync` never publishes at the root, so it was latent, and a unit spec
in `test/secrets.test.sh` now pins it. Two new specs were vacuous as first
written -- `(( rc != 0 )) && assert ...` records nothing when rc is 0 -- and one
of them was hiding the still-open subset gap; both now fail explicitly. A
root-level CLI spec that passed with and without the bug was replaced by the
unit one. The existing change-list failure shim was retargeted to `diff-tree`.

Specs: fourteen new across `sync` and `secrets`; every one failed before its
fix. Mutants caught: change list limited to `written[]` with hooks on, no
directory names, the name back in the ignored warning, `commit-tree` stderr
uncaptured, no subset check. `sync` 96/0, full suite **1534/0**. Real home
into a throwaway clone, first full sync: 562 files, both Omarchy links, parent
equal to the captured base, no temporary files, clean status, 10.5 s; a second
sync reports up to date.

**Open, for their own PRs:** `report_secrets` and the bundle's
`refusing to build` still print the matched line (journal); publishing into
the worktree during a merge is refused only with `--commit`.

Decisions recorded from the same consultation, pending their own PRs:
`audio` ships enabled (with `~/.local/state/wireplumber` excluded and the
LADSPA dependency tested in the VM first); systemd unit content and `agents`
ship `enabled:false` until this gate has been through a release; `agents` uses
a per-file selection with a warning for unclassified entries, `copy` mode, and
mixed files (`~/.claude.json`, Codex/Grok `config.toml`) excluded; restore
reports which units to re-enable instead of enabling them. The `allowList`
manifest field is read by no code and needs its own fix.

**Merged with #3 and #4 (2026-10-21).** `origin/main` (with Corey's #3 staging
scan and #4 veto) merged into this branch. Code merged clean; `docs/PLAN.md`,
`test/secrets.test.sh` and `test/sync.test.sh` conflicted only because both
sides appended blocks at the same point, rebuilt as main's block then this
one's. The suite then had five failures, all the same cause: #3's staging scan
refuses before publish, so these specs never reached the pre-commit gate.
Adapted: SC1 and SY8 assert the common `app/creds.txt` (the staging refusal
prints the staging path); SC5 now asserts that `sync` without `--commit`
refuses a token too and publishes nothing, #3's intended policy; SY71B checks
the ignored-file warning with an ordinary ignored file, since a token in a
name is refused before the warning exists. SY7, the clean filter that removes
a token (git-crypt): this gate alone judged the stored blob and let it
through, as push does; #3 refuses the plaintext in staging. Breno decided for
0.4.8: refuse and document in the release notes (the user excludes the file or
adds an exception). New SYI covers the case only this gate sees, a clean filter
that ADDS a token to a clean staging file: refused, history clean, the refusal
names `configs/app/creds.txt, line 1` and not the token.

**`scan_files` keeps nothing on disk.** The open note from #3 (a signal
mid-scan leaves the names lists in `$TMPDIR`) was first planned as a trap that
saves and restores the caller's. Measured: inside `$(...)`, both callers' form,
`trap -p` reports the parent's handler although it is not active there, so
restoring it would have installed the CLI's dispatch logger in the subshell.
The names pass now feeds the lists to grep through a pipe and reads the hits
from a process substitution, each status read with `wait "$!"` as the content
pass does; no file, so no mode, no failed redirect read as "no match", nothing
for a signal to leave. Specs: grep's stdout on the names pass is a pipe and
TMPDIR is empty while it runs (fails on the previous code), a failing names
grep refuses, a TERM mid-scan ends with 143 and an empty TMPDIR, the caller's
traps are untouched. Real staging (669 entries): 0.058 s.

**Round omabackup-78 (verification of the round-71 fixes, the merge and
`9703505`).** Both closed every round-71 finding but one half, and the locale
finding of round 73 at this gate; merge and `9703505` approved. Open:
rev-2 P2, introduced by `26a0434`: a path that changes type (file `foo` to
`foo/bar`, or `dd/x` to file `dd`) makes `git add` drop the old entry, the
check for paths this run did not write counted that deletion, and every sync
of the repository refused from then on, blaming a hook; `c515b0c` committed
it. P3 from both (the open half of round-71 rev-2 #2): push reads names from
`rev-list --objects`, which ends a name at its first newline, so a rule
anchored with `$` matched that piece in push and not the joined name here or
in staging. rev-2 also asked for a CLI spec only this gate sees for a file
name.

**Fix.** The check reads `diff-tree --name-status` and accepts a deletion only
when a written path implies it (`w` below the deleted path, or the deleted
path below `w`); any other deletion or change still refuses, and the message
no longer presumes a hook. `scan_tree` adds, after the joined names and
directories, one line per piece between newlines, each mapped back to its
entry and reported once per rule; `scan_files` does the same for names and
symlink targets. Specs: file to directory and directory to file commit (fail
on `9703505`), an injected unrelated deletion still refuses (a mutant that
accepts every deletion fails it), a name with a newline under a `$` rule is
refused end to end and by `scan_tree`, `scan_files` and a symlink target
directly (fail on `9703505`), and a file name matched only on its repository
path is refused by this gate (`changed path #`).

**Round omabackup-79 (verification of `3517e5a`).** Both closed the round-78
findings. Both found the same new exposure (rev-1 P2, rev-2 P3): a directory
hidden by its piece before a newline got a hint, and `_scan_dir_hint` looks for
the match only on the joined name, so it printed the directory it had just
hidden (the value itself, right after `in cfg/`). rev-2 P3, from `26a0434`: a
written path was accepted whatever its status, so a hook or wrapper deleting
it from the candidate dropped it from the backup in silence. **Fix:** no hint
for a path with a newline; a written path deleted from the candidate refuses
(the type-change deletion is never of a written path, so it still passes); the
symlink-target dedupe has its own array. Three specs, each failing on
`3517e5a`.

**Round omabackup-80 (verification of `e57fd06`).** Both reviewers approved,
with no open finding. Before the push, the test literals shaped like
credentials (`password = "…"`, `secret=…`) were split in every commit of the
branch, the way GitGuardian forced on #3; commit messages, authors and dates
are unchanged and the branch head became `e904992`. Full suite on it:
**1617 passed, 0 failed**. Opened as PR #5, GitGuardian green on the first
run, merged as `f9c2bac` (merge commit, pinned to `e904992`).

#### Marketplace release `0.4.8` (2026-10-22)

Ships #3 (staging scan before publish, Corey), #4 (`error:` veto across every
package list, Corey) and #5 (scan before the sync commit). The release commit
bumps `manifest.json` to `0.4.8`, adds the `CHANGELOG.md` entry with a "Read
before upgrading" section, and extends the README's "Before a sync publishes"
paragraph with the commit scan and the clean-filter case. As decided for this
release, a file encrypted by a clean filter (git-crypt) is refused when its
plain text in staging matches the deny-list; the user excludes the file or adds
an exception. The annotated tag `v0.4.8` and the GitHub Release point at the
release commit.

**Marketplace.** Issue `#7773` is closed: the maintainers published
`d2f22b3` (0.4.7 plus its docs commit) on 2026-10-03, after HANCORE-linux asked
for the target to be the default branch HEAD. 0.4.8 goes through a new
`[Verify]: OmaBackup 0.4.8` issue whose target is the release commit, which
must still be `main`'s HEAD when it is opened and validated.

**Next.**
1. Keep `main` at the release commit until the marketplace validates it, or
   update the issue's target after any later commit.
2. Mark GitGuardian incidents 38833297 and 38833298 (the test literals flagged on #3)
   as false positives.
3. Design for per-user custom paths (`herdr-ask`), then the `audio`, systemd
   unit and `agents` groups, which this release unblocks.
4. The main checkout at `~/Devs/omabackup` is still at `56785dc` with the
   uncommitted `docs/PLAN.md` edits and untracked `docs/plans/`; reconcile it
   with `origin/main` by hand before working there.

### Bundles and state readable by their owner only (0.4.9, 2026-10-22)

**The finding.** HANCORE-linux, reviewing `55c0314` on marketplace issue
`#12564`: the bundle is the whole dotfiles history in the clear, zstd created
it 0666 filtered by the umask, `_push_dir` copied it mode and all, and the
shipped services set no `UMask`. Under the usual 022 every bundle in the cache
and in a `dir` destination was 0644, so a NAS mount or a removable drive
exposed it to other local users. Measured here: all 448 cache entries 0644 in
a 0755 directory, protected only by the 0700 home. The gap predates 0.4.8.

**Round omabackup-81 on the first fix** (`cf94f56`: umask 077 around zstd and
cp, chmod on a cache hit). rev-2 approved; rev-1 asked for changes. Both
showed the cache-hit chmod never meets an older version's entry, since the key
carries the tool's fingerprint and nothing prunes the cache, and that copies
already in a destination stay 0644. rev-1 also found the same class in
staging, the JSON normalization, the repository the config assistant creates
and `restore --into`, plus default ACLs. Breno chose to fix everything cheap
in 0.4.9 and to document default ACLs on a destination as a limitation.

**The fix** (`8f0d911`, then `--no-dereference` from round 82). The state
directory and the cache lose group and other access on every collect and
build (`go-rwx`, not 700: 700 re-granted the owner's write bit and broke a
coverage spec that makes the state read-only). A push tightens its own older
bundles in a stamped destination, best effort, with `chmod --no-dereference`
because rev-1 showed in round 82 that find chooses the entry and chmod
resolves the name again, so a shared destination could swap it for a symlink
in between. `restore --into`, the assistant's new repository and the sorted
JSON temp file are created under umask 077, the JSON then taking its source's
mode. Both units run with `UMask=0077`, which reaches an installed unit only
through `omabackup reload` or `install`: round 83 (rev-2) found that
`omarchy plugin update` only fast-forwards the checkout, revalidates and
rescans, and never calls `reload`, contrary to what an older entry above and
a comment in `cmd_reload` said. The 0.4.9 notes tell the user to run
`omabackup reload`; having the CLI refresh its own units is a possible later
change. Fourteen specs, each failing before its fix except the three
controls (a foreign file untouched, a failing chmod, the push landing).

Round 83 also corrected two lines of the draft notes (rev-1): the manual
`chmod` for unstamped destinations now carries `--no-dereference`, and the ACL
note no longer claims the migration leaves ACL-granted access alone.

**Not done here.** Cache pruning (unbounded growth, 448 entries here). Existing
dotfiles repositories keep their modes. Destinations without the stamp need
the manual `chmod --no-dereference 600` the 0.4.9 notes give; on vfat or exFAT
drives only the mount options (`fmask`, `uid`) decide who can read a bundle.
A default ACL on the state directory could still open a new cache file, since
zstd asks for 0666 and a default ACL replaces the umask; documented, not
handled (round 84, rev-1).

**Marketplace.** `#12564` keeps its number; its target moves to the 0.4.9
release commit, which must stay `main`'s HEAD until the maintainers verify it.

### The panel drives its own bundled CLI first (2026-10-22)

Contributed by Corey Tyhurst. A standalone fix outside the phase plan.

**The gap.** `resolveProc` in `Panel.qml` asked PATH for `omabackup` first and
fell back to the plugin's bundled copy only when nothing on PATH answered.
Nothing in this project puts `omabackup` on PATH, so on an ordinary install
the two are the same file. On a machine with some other program installed
under that name, the widget drove that program with this plugin's verbs and
read its output as status.

**The change.** The bundled copy is asked first. PATH stays as the fallback
for a checkout loaded from outside the plugin directory, where the bundled
path does not exist. One shell string swapped, and the comment above
`fallbackCli` now says what the lookup is for rather than "on PATH when
installed".

**Specs.** Three in `test/panel.test.sh`. The resolver command is cut out of
the real `Panel.qml` with `sed` and run with `sh -c` against fakes, so no
quickshell is involved and the spec cannot drift from the source. Both
present: the bundled copy wins (fails on `main`). Bundled copy absent: PATH
answers. Neither: empty output, so `cliMissing` can be set. The two controls
pass on both.

`./test/run.sh panel` -- **75 passed, 1 failed** (the title-row eliding probe;
the container has no display fonts). Full suite in a network-less Arch
container -- **1632 passed, 2 failed**, against `main`'s **1629 passed, 2 failed** at
`8b6b15a`. The failing set is identical to main's: the title-row eliding probe (no display fonts) and the VM preflight (no QEMU). Not run on a live Omarchy session.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

**Review 85.** Both reviewers found that the "neither" spec passed without
running the resolver: `PATH="$RS/path-absent" sh -c` could not find `sh`
either, so the output was empty and `-z` passed. The spec now resolves `sh`
first, requires exit status 1, and fails if the extracted command is empty;
with the resolver changed to print a path when nothing exists, it fails
where the old one passed. The `recentLog` comment that still said PATH comes
first was rewritten, and the comment above `fallbackCli` now says a checkout
loaded alongside a marketplace install talks to the installed CLI.

### The push refusal says where, never what (2026-10-22)

Contributed by Corey Tyhurst. The open item from the 2026-09-30 section:
`report_secrets` still printed the matched line.

**The gap.** The push refusal printed each hit as `scan_secrets` gave it,
commit, path, line number and the line itself, cut to 160 bytes. push runs
from the hourly timer, so the token went to the journal on every run until
the history was rewritten. A hit on a file name or a commit message printed
that name or message line.

**The change.** `scan_secrets` emits `<rule>\t<where>\t<evidence>`. `<where>`
is built while the commit, path and line are still separate (git grep's
`<rev>:<path>:<line>:<text>` cannot be split back once a path holds a colon),
and it names no path or ref that a rule matches, judged whole and per `/`
part (`_scan_name_hidden`). `report_secrets` prints the rule and `<where>`
only. The evidence field keeps the existing specs that read `scan_secrets`
directly unchanged. The bundle's `refusing to build` prints `scan_files`'
output, already redacted in review omabackup-73, so it is untouched.
`docs/DESIGN.md` §6 states the rule.

**Specs.** Five in `test/secrets.test.sh` on one repo holding a GitHub token
in a file, an AWS key id as a file name and a Slack token in a commit
message: none of the three is printed, the content hit reads
`leaked.conf, line 1`, and the message hit still names its commit. The first
four fail on `main`; the last is the control.

`secrets` -- **149 passed, 0 failed**. Full suite in a network-less Arch
container -- **1634 passed, 2 failed**, against `main`'s **1629 passed, 2
failed** at `8b6b15a`. The failing set is identical to main's: the title-row
eliding probe (no display fonts) and the VM preflight (no QEMU). Not run on
a live Omarchy session.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

**Review 85.** Both reviewers found one leak left: `git grep` quotes a path
holding a control or non-ASCII byte and writes a newline as a literal `\n`.
Against a file named `foo`, newline, AWS key, that `n` sat against the key,
`\bAKIA` no longer matched, the name was judged safe and the key was printed
in `<where>`. A quoted path is now never shown: the hit gives its commit and
line only. The spec on a real repo with that file name failed before the fix.
The message `case` also lists `commit:*` explicitly, and an unknown label
prints "(location not shown)" instead of the label.

Still open, older than this PR: the refusals raised while reading the refs
print the ref name as it is ("the tag chain at ... is deeper than 32",
"cannot read the tag object at", "names no target", "cannot identify what
tag ... points at", "cannot read the blob at"), so a ref named after a token
would reach the journal when one of them fires (review 86, rev-2).

### The secrets group encrypts for age recipients (2026-10-31)

Step 1 of 5 of the secrets plan. The other steps are recorded below.

**Starting point.** Before this, the CLI encrypted nothing. The `secrets`
group was disabled, its `allowList` was accepted by the validator and read by
no code, and the two `.age` files in the dotfiles repo were made by hand with
`age -p`, which no timer can refresh (DESIGN §11.4).

**The design** comes from consultation omabackup-26 (both reviewers) and
Breno's decisions of 2026-10-31.

- The group has a new mode, `age`. The shipped manifest enables it, and it
  stays a no-op until `~/.config/omabackup/secrets/files.json` exists.
- That file and `recipients.txt` are local configuration. The repo is never
  the authority on who can decrypt. A changed recipients file stops the sync
  until `omabackup secrets accept` records it.
- Each file is read once into a private directory, hashed and encrypted from
  that copy with `age -R`. It reaches the repo as `secrets/age/<name>.age`,
  next to an encrypted `_index.age` that holds each file's live path and mode.
- Local state keeps a sha256 of each plaintext, the recipients' fingerprint
  and the ciphertext's sha256. When all three still match, the sync reuses the
  ciphertext already in the repo, so an unchanged secret is not a new commit.
  The hash is never published.
- A header gate in staging and on the blob about to be committed refuses any
  file under `secrets/age/` that does not start with `age-encryption.org/v1`.
  It is the only gate that works there: the deny-list reads text.
- `secrets drill -i` decrypts everything with a person's identity, compares it
  with the live files and records the date per recipient. `verify` warns on a
  recipient never drilled, or not drilled in 90 days.
- `secrets restore -i` plans by default. `--apply` writes, and `--force`
  replaces a file that differs. Because age does not authenticate the sender,
  the index is treated as input: an entry is restored only to a plain name
  under `~/` with no `.` or `..` component.

**Specs.** There were 42 in `test/vault.test.sh`, each driving the CLI. The
first 40 were written before the code and 28 of them failed against it; the
other 12 are guards that held vacuously, such as "the drill never prints the
secret". The last two cover the forged index and a `files.json` path outside
`~/`. Both failed before their fix and pass after. The encrypted rescue
identity (`-i` on an `age -p` file) needs a terminal for the passphrase and is
not covered by a spec.

**Review 87.** Both reviewers asked for changes. Each fix below has a spec
that failed before it.

- **Large secrets.** The commit gate read the blob through a pipe that `head`
  closed early. Under `pipefail`, a secret above about 64 KiB looked like
  plaintext, and every sync after it failed. The blob is now written to a
  file first.
- **Overlapping groups.** A secret inside a tree another group copies was
  also staged in the clear. Review 88 replaced the first fix; see below.
- **Ciphertext checked before staging.** Each output is produced in the
  private directory and checked for the age header there, so neither an age
  that writes plaintext and then fails nor a bare `collect` leaves anything
  in staging.
- **Recipients.** They are read once, and the sync hands age the same
  normalized lines that `accept` fingerprinted. `accept` also runs each key
  through age's parser, so a bad checksum or a space inside a key is refused
  there.
- **Restore.**
  - The real directory must sit under `~/`, checked before and after it is
    created.
  - The temporary file is a new one made by `mktemp`.
  - The mode keeps only the owner bits and is at least 600.
- **Private writers.** The state, accept and drill files are written through
  `mktemp` and a rename.
- **Drill.** It takes one identity at a time, so a file holding A and B
  cannot stamp B as proven.
- **Paths.** `files.json` follows the same path rule as restore.
- **Leftovers.** Each run removes the plaintext directory a dead run left in
  the persistent fallback.
- **Artifact restores.** A restore plan from an artifact now names
  `secrets/age/` and the command that restores it.

**Review 88.** Excluding the secrets from other groups by spelling left
holes: a symlinked spelling, a hardlink, a trailing space, and the
tracked-only and triple collectors, which never read the exclusions. It is
replaced by two checks.

- Before any collector runs, `collect` refuses a secret whose real path is,
  or lies under, the real path of anything another group collects. The
  triple group counts too, since its patches carry file contents as text.
- After the collectors run, any staged file with the same size and sha256 as
  a secret read in that run refuses the whole collect, whatever its name.

Other fixes in this round:

- An empty `files.json` is the group switched off, not an error.
- A leftover directory with no owner PID in its name is kept.
- The restore plan refuses a destination outside `~/` just as `--apply`
  does.
- The restore temporary is removed by the EXIT trap.
- `files.json` refuses a path ending in whitespace.

Restore still checks and then renames by path rather than holding directory
descriptors. Review 89 showed why "anyone who can swap a directory can edit
`~/.bashrc`" does not hold for a subdirectory shared with another account,
so that case is now refused instead (below).

**Review 89.** Both reviewers found that the byte check depended on the
secrets group running. With `--groups` leaving it out, or with
`enabled:false`, a copy of a secret was committed in the clear. Each fix
below has a spec that failed before it.

- The declared files are now fingerprinted at the start of every collect,
  whichever groups run.
- A failed listing or hash refuses the collect, and the refusal never names
  the copy, whose name could be the secret.
- A restore's temporary is refused by its reserved name, since it may hold
  an older version that no current hash matches.
- An empty list needs neither age nor recipients, in collect and in verify.
- Restore refuses a destination when any directory between it and `~/` is
  not owned by the user or is writable by group or others.

A known limitation, kept on purpose: a secret under a path another group
collects is refused even when that group's `exclude` or the manifest's
`excluded[]` names it. Exclusions compared by spelling were what failed in
rounds 87 and 88. None of the secrets Breno plans to add lies under a group
in the shipped manifest.

**Review 90.** rev-2 approved. rev-1 found five more ways around the byte
check or the restore checks, each now covered by a spec that failed before
the fix.

- A restore's temporary is refused on every collect, with or without a
  `files.json`: a machine that only ever restored has no list but can still
  hold one.
- A git plugin's patch carries a file's bytes as `+` lines, so a copy of a
  secret inside a plugin no longer matched by hash. The plugin's files are
  now checked before the patch is made, for the secret's bytes and for the
  reserved name.
- A declared secret that is a symlink, is not a regular file, or is over
  1 MiB is refused before any collector runs, whichever groups are
  selected. collect_age uses the same check.
- The fingerprint reads each secret once into the private directory and
  takes both its size and its hash from that copy. Taken from the live path
  at two moments, they could describe two versions and match no file.
- Restore also requires every directory above the home to belong to root or
  to the user, and one that others can write to to have the sticky bit.
  Otherwise whoever owns that directory could rename the home between the
  checks and the write.

**Review 91.** Both reviewers asked for changes. Each fix below has a spec
that failed before it.

- rev-2: on a machine that only restored there is no `files.json`, so a
  restore that wrote a secret under a path another group collects was
  committed in the clear by the next sync. Restore now refuses such a
  destination, in the plan and in `--apply`, with the same real-path rule
  collect uses. rev-2 left open whether to refuse or only warn. It refuses,
  for symmetry with collect.
- rev-1: a git plugin's patch also carries HEAD's version of each file it
  touches, as removed and context lines. A copy of a secret committed in a
  plugin, then edited or deleted, is now checked as HEAD has it, and so is
  a restore's temporary deleted from HEAD.
- rev-1: restore decrypts ciphertext anyone holding the public keys can
  write. Each secret and the index are now capped at 1 MiB once decrypted,
  the index at 1000 entries, and each decrypt at 60 seconds
  (`OMABACKUP_SECRETS_DECRYPT_TIMEOUT`). The partial plaintext is removed
  on every failure.
- rev-1: an index with control characters is refused before anything is
  printed, since the plan is the control a person reads. `files.json`
  refuses them as well.

The byte check over staging now keeps its listing in memory, so it runs
even when the state directory is not writable. It skips a staged directory
it cannot list, which publish could not read either. Two coverage specs
caught that once the check ran on every collect.

**Review 92, the last of six rounds.** rev-2 approved. rev-1 found three
more gaps, each now covered by a spec that failed before the fix.

- `--groups` narrowed the groups restore compared a destination with, so
  `secrets restore --groups secrets` could still write a secret where the
  next full sync collects it in the clear. The comparison now always uses
  every enabled group, in restore and in collect.
- Collect could write an index that restore refuses. Collect now refuses a
  list of more than 1000 files and an index over 1 MiB, the limits restore
  applies.
- `OMABACKUP_SECRETS_DECRYPT_TIMEOUT=0` switched the deadline off, because
  GNU timeout reads 0 as no deadline. The override must be a whole number of
  seconds from 1 to 9999.

With six rounds used, the unit went to the scout's third analysis
(`omabackup-27`) instead of a seventh round. The scout confirmed the three
fixes and found one more gap: restore accepted a destination inside the
backup itself, so an index naming `~/<repo>/x.env` wrote the plaintext into
the backup's worktree. Restore now refuses any destination inside the
configured repo, the directory `--from` names, or the git tree holding it,
by real path, in the plan and again before `--apply` writes. The scout also
pointed to a cheap spec for the index-over-1-MiB refusal: 280 names for one
file with a long path, and a stand-in age. That spec found that the index
was passed to jq as an argument, so any index over 128 KiB broke collect
with "Argument list too long". It now goes through stdin.

A second known limitation, from rev-2: restore refuses a home that is
writable by its group, even on a distro where that group has only the user
in it. The Omarchy home is `700`, and the refusal says what to change.

Still open, for Breno: whether a restore on a machine that has its own
`files.json` should cross-check the index against it. Today the printed plan
is the control, and on a new machine there is no `files.json` yet.

**Breno's decisions for the remaining steps.** Disaster recovery only, not
sync between machines. The keyring (`Default_keyring.keyring`, which has no
password on this machine: LUKS plus sddm autologin) and the NSS database go
into a vault kept only next to the `dir` bundle, never in git history. The
`.env` files, SSH and rclone stay in git, encrypted. There are two
recipients: identity A in 1Password and identity B wrapped with a passphrase
Breno memorizes. Out of scope: StripeCLI.keyring, login.keyring.bak,
user.keystore (207 bytes, no certificate), the ssh `.bak` files, gnupg and
kwallet. The order is:

1. the mechanism (this section);
2. the `.env` files and SSH;
3. the NSS database, through `sqlite3 .backup`;
4. the keyring plus `keyrings/default`, with a restore runbook;
5. a Secret Service export, only if the goal changes.

**Migration.** Breno adds `rclone.conf` and `khronos.master.key` to
`files.json`. The old `secrets/*.age` files stay where they are, since publish
never deletes, and are removed by hand after the first drill passes.

### Refusals raised while reading the refs name no matching ref (2026-11-01)

Contributed by Corey Tyhurst. Closes the "still open" paragraph at the end of
the 2026-10-22 section, "The push refusal says where, never what" (review 86,
rev-2).

**The gap.** Five refusals in the walk over the refs printed the ref name as it
is, and the walk runs before any rule, so a ref named after a token reached the
journal with no hit ever reported.

**The change.** `_scan_ref_label` judges the name with `_scan_name_hidden` and
prints `(a ref whose NAME is not shown)` when a rule matches, or the name
through `_scan_safe` when none does. All five call it. Each is still a refusal.
`for-each-ref` does not quote, so unlike the paths from `git grep` the rules
meet the raw name and nothing is hidden unread.

**Specs.** In `test/secrets.test.sh`: a real chain of 34 nested tags, and a
PATH shim failing exactly one git call for the other four refusals. Also a token
as one part of a ref name, and a token behind a non-ASCII byte. Seven fail on
`main`; two are controls.

`secrets` -- **167 passed, 0 failed**. Full suite in a network-less Arch
container -- **1655 passed, 2 failed**, against `main`'s **1639 passed, 2
failed** at `928b589`. The failing set is identical to main's: the title-row
eliding probe (no display fonts) and the VM preflight (no QEMU). Not run on a
live Omarchy session.

**Review 93**, with PR 8 on top of `main` at `f079b50`. Both reviewers approved.
Rev-2 noted that `nested-33` alone is 33 tag objects deep and is refused too,
so the key spec relies on `refs/tags/AKIA...` sorting first; `seq 1 32` would
remove that. Suggested to Corey as a follow-up. Rev-1 first stopped its
attestation because `herdr pane current --current` returned the focused pane of
another space: the Codex sandbox hides `HERDR_*`, so the command falls back to
the UI focus. Its `herdr agent get` matched, and it wrote its verdict after the
dispatcher had closed the round as partial, blind to rev-2's. Full suite on main
with PRs 8 and 9: **1771 passed, 0 failed**.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### The usage text names every verb a person runs (2026-10-23)

Contributed by Corey Tyhurst. `omabackup help` left out `install`, `sync`,
`bundle` and `push`, four verbs the dispatch accepts and a person runs by
hand. They are added, and `test/help.test.sh` cuts the verbs out of the real
dispatch `case` and checks both directions, with `log-event` and `kill-group`
named as internal on purpose. The "every verb" spec fails on `main`; the
other two are controls. `help` -- **3 passed, 0 failed**. Full suite in a
network-less Arch container -- **1642 passed, 2 failed** against **1639
passed, 2 failed** at `928b589`, failing set identical (title-row eliding
probe, VM preflight). Not run on a live Omarchy session.

**Review 93**, the same round as PR 9's. Both reviewers approved. Both found
that the extraction only sees an arm written on one line with one label and
`cmd_` on it; rev-1 showed that an alias (`foo|bar)`) or a body on the next line
is skipped and then neither direction fails. Rev-2 added that the `sync` line
omits that verify can stop the commit. Both suggested to Corey as a follow-up.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### A passphrase-wrapped identity is accepted in its armored form (2026-11-02)

Found while writing Breno's setup runbook for the secrets group. Identity B is
wrapped with `age -p` and printed, and only the armored form (`age -p -a`)
survives paper. `_secrets_load_identity` recognised a wrapped identity by the
binary header alone, so the armored file was read as a plain identity and
refused with "holds no age identity". `_secrets_identity_wrapped` now takes
either header, `-----BEGIN AGE ENCRYPTED FILE-----` included, and age unlocks
both. The gate on `secrets/age/` still takes binary only.

**Specs.** A stand-in age plays the person typing the passphrase: `age -d --
<file>` unlocks with a key of its own and every other call goes to the real
age. The binary form passes before and after (control). The armored form
through drill and through restore, and an armored file that does not unlock
being refused as "could not unlock", fail before the fix.

**Review 94.** Both reviewers approved, rev-1 after a PTY probe with the real
age (binary, armored and CRLF unlock; a plain identity whose comment names the
header stays plain; a wrong passphrase is "could not unlock"). Rev-2 found that
age skips blank lines above the armor header and the detection did not, so a
copy typed back from paper with an empty first line was refused as "holds no
age identity". The first line that is not blank is now the one judged; the spec
with blank lines on top failed before that change, and a plain identity whose
comment names the header is a control. Out of scope and older than this: a
wrapped identity given through a symlink is read as plain, binary or armored.
`vault`: **117 passed, 0 failed**.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### Release 0.5.0 (2026-11-02)

Minor version: the `secrets` group is new. It carries #6 and #7 (both from
Corey Tyhurst), #8 and #9 (Corey, review 93), #10
(the secrets mechanism, rounds 87 to 92 and the scout) and #11 (the armored
identity, rounds 94 and 95). `manifest.json` goes to 0.5.0, the only place the
version lives.

**This machine, before the release.** The timers ran the main checkout at
`~/Devs/omabackup` (`56785dc`, which reports 0.4.4), not the plugin, because
`install` had been run from there; the plugin itself was at `d2f22b3` (0.4.7).
On 2026-11-02 `omarchy plugin update` moved the plugin to `main`'s HEAD
(`3e37b79`: it follows the default branch, not the marketplace tag), and
`install` was rerun from the plugin's `bin`, so both units now start
`~/.config/omarchy/plugins/brenoperucchi.omabackup/bin/omabackup` with
`UMask=0077`. A manual sync and push both succeeded. The main checkout keeps
its uncommitted `docs/PLAN.md` and `docs/plans/` and is no longer used by the
timers.

**Marketplace.** A new `[Verify]: OmaBackup 0.5.0` issue targets the release
commit, which must stay `main`'s HEAD until the maintainers verify it. The
standard-installation box stays unchecked, as on `#12564`: `install` is a
manual step.

**Review 96, on the notes.** Both reviewers checked every claim against the
code since `v0.4.9`; both asked for the test count, left as a placeholder until
the full suite on the release commit finished. Both found the panel line too
narrow: another copy of OmaBackup on PATH is affected too. Rev-1 asked for the
`.omabackup-restore.*` refusal, which runs on every collect, and for the
declared-file checks holding under `--groups`; rev-2 had judged the name
unreachable from 0.4.9 and left it out, so the notes now state it as a fact
without calling it a likely upgrade problem. Rev-1 also asked that reused
ciphertext depend on unchanged recipients and local state, as `_secrets_seal`
does. Rev-2 added the `OMABACKUP_GROUPS` case (a manifest of one's own keeps
the old `secrets` group) and that the panel change needs a shell restart. No
unit changed since 0.4.9, so `reload` is not needed for the services.

### The plaintext hash stays off the command line (2026-11-02)

**The finding.** HANCORE-linux, reviewing `427e49f` on marketplace issue
`#13671` (Low): `_secrets_seal` hashed each secret's plaintext with an unsalted
SHA-256 and handed it to `jq` as `--arg p`. Any local account can read another
process's arguments in `/proc/<pid>/cmdline`, so one watching a sync could
test guesses at a short or predictable secret offline, the private files and
age notwithstanding. It never exposed the plaintext itself. The same call
carried the index's hash.

**The fix.** The hash goes to `jq` through stdin, after the state, as a second
JSON value read with `input`; `printf` is a builtin, so nothing is exec'd with
it. The state file keeps the same fields, so an existing `secrets.json` still
matches and nothing is re-encrypted on upgrade.

**Review 98.** Both reviewers found a second verifier of the same kind, already
in 0.5.0: `_secrets_blob_flagged` read a blob in a git plugin's HEAD with
`git cat-file blob <oid>`, and the object id is an unsalted SHA-1 of a header
with the size and the blob's bytes, so it tests guesses the same way. It ran
only for a blob the size of a declared secret, and when
that blob was a secret's copy the refusal came after the id had been on the
command line, again on every timer run until the copy left the plugin. The id
now goes to `git cat-file --batch` through stdin; the header must read
`blob <size>` with the size `ls-tree` gave, exactly that many bytes are
hashed, and any other answer, a missing object included, still refuses. Both
also showed the first specs too narrow: rev-2 that a fixed list of commands
missed this case, rev-1 that the original leak passed them once `jq` was
called as `/usr/bin/jq`. The specs now wrap every command in `/usr/bin`, the
production PATH, and require the two `jq` calls that record the state and a
`git cat-file` call in the log. Rev-2 traced all of `/usr/bin` through
accept, sync, verify, drill and restore and found nothing else derived from
a declared secret's plaintext on a command line. The deny-list scans still
pass the ids of ordinary files' blobs to `git cat-file`; no declared secret
reaches them, since the staging gate refuses its bytes first. The index's own
fields (name, live path, mode) still pass through `jq` arguments; those paths
are already in the arguments of `stat` and `cp`, and the names in the
repository.

**Review 100.** Both approved. Rev-2's two P3s were taken: the specs search
for the first 12 or 16 hex digits of each hash, so an abbreviated id is caught
too (`cat-file blob "${o:0:12}"` passed before), and the sentence above is
limited to a declared secret's plaintext.

**Specs.** Against `427e49f` three fail: the secret's hash, the index's hash,
and the plugin blob's id (a secret holding a NUL byte, so the hashed bytes
must be the blob's exactly). With `/usr/bin/jq` on the state line, the log
check fails. Controls: the state still records the hash and an unchanged
secret keeps its ciphertext; a blob of a secret's size that is not the secret
still syncs. `vault`: **124 passed, 0 failed**.

**Not done here.** `secrets.json` still stores the unsalted hash, 0600 in the
0700 state directory, where only the same user or root can read it, and they
can read the live file too. A keyed hash would protect it if that file ever
left the machine, at the cost of a key to keep beside it; both reviewers
advised against it in this fix.

### The deep tag chain spec refuses only the ref under test (2026-11-04)

Contributed by Corey Tyhurst. Takes the follow-up review 93 left on PR 9 (see
"Refusals raised while reading the refs name no matching ref").

**The gap.** The fixture built 33 nested tags, and `nested-33` alone is over
the walk's bound of 32, so the key spec tested the key only because
`refs/tags/AKIA...` sorts before `refs/tags/nested-*`.

**The change.** The nested chain is 32 deep, so only the key's tag and
`aaa-chain` go over, and a new control expects the chain alone to scan clean.

**Specs.** On a copy of `main` with `_scan_ref_label` printing the raw name and
the key renamed to sort later, `main`'s deep-chain spec still passes (the
refusal names `nested-33`); with this change it fails on the key. `secrets` --
**168 passed, 0 failed**. Full suite in a network-less Arch container -- **1776
passed, 2 failed**, against `main`'s **1773 passed, 4 failed** at `427e49f`
(title-row eliding probe, VM preflight, and on `main` also the Config TUI
Escape spec, which fails only under full-suite load). Not run on a live Omarchy
session.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### The usage-text spec reads every arm of the dispatch (2026-11-04)

Contributed by Corey Tyhurst. Takes the two follow-ups review 93 left on PR 8
(see "The usage text names every verb a person runs").

**The gap.** `test/help.test.sh` kept only an arm written on one line with one
label and `cmd_` on it, so an alias (`foo|bar)`) or a body on the next line was
skipped and neither direction failed. The `sync` line said `--commit` commits,
while `cmd_sync` skips the commit when verify fails on coverage or nothing
changed.

**The change.** One awk pass reads every arm label of the last
`case "$CMD" in` block, split on `|`, dropping `""`, `*` and `__*`; `help` is
named as internal. The `sync` line reads "collect, scan, publish into the repo
and verify; --commit commits if verify passes", on two lines.

**Specs.** On a copy of `main` with `prune|gc)` and a two-line `wipe)` arm
added, `main`'s spec passes 3/0; with this change "every verb" fails and names
`gc prune wipe`. `help` -- **3 passed, 0 failed**. Full suite in a network-less
Arch container -- **1775 passed, 2 failed**, against `main`'s **1773 passed, 4
failed** at `427e49f` (title-row eliding probe, VM preflight, and on `main`
also the Config TUI Escape spec, which fails only under full-suite load). The
container now has `age`; without it 60 secrets-group specs fail there. Not run
on a live Omarchy session.

**Review 101.** Both reviewers found that the awk still skipped arms bash
accepts: `prune | gc)` and `wipe )` with spaces, and `(wipe)` with a leading
paren. Each one left the verb out of the usage text with all three specs green
and the count at 19. The awk now takes a leading `(`, trims the spaces around
each label and strips its quotes; a line starting with `#` is not read. A new
spec runs the extraction on a fixture dispatch with every one of those shapes,
plus a two-line arm, a comment, `__hidden`, `""|help` and `*`, and checks the
exact list. It failed on the first awk (`around`, `paren` and `spaced` missing,
quotes kept) and passes now. Against the real `bin/omabackup`, `prune | gc)`,
`wipe )`, `(wipe)` and the two mutants above all fail "every verb" and name
the verbs, while `#prune)` and `"sync")` change nothing. The extraction still
reads only the dispatch's four-space indent. Rev-2 also noted that a passing
verify is needed for a commit but is not enough (the deny-list on the commit,
a path sync did not write, a branch change or nothing to commit also stop
it), so the `sync` line says "--commit commits only if verify passes".

**Review 102.** Rev-1 found that the wider pattern took prose or a command at
the dispatch's indent with a `)` in it (`command example)` added inside the
usage heredoc, or `printf '%s\n' 'done)'`) as a verb. That fails the spec
without any verb having changed, so it is noise rather than a miss, but it is
cheap to close: a line counts only if every label, once trimmed and unquoted,
is letters, digits, `_` and `-` (or `*`). The fixture now holds both lines and
failed on the 101 awk with `a line of prose` and the `printf` text in the
list. With the check, the real dispatch still gives the same 19 verbs, the
arm mutants above still fail, and the heredoc line changes nothing.

**Review 103.** Rev-2 found the opposite case: a label with a glob or a dot
(`log-*)`, `[Ss]ync2)`, `st|stat?)`, `self.update)`) failed that class, so the
whole line was dropped and the verb went missing with every check green. The
class now also takes `.` and the glob characters `*?[]!`. Prose and the
`printf` line are still refused, since they hold spaces, inner quotes or a
backslash. The fixture gained `log-*|dot.ted|x_1-y)`, which failed on the 102
awk and passes now. On the real `bin/omabackup` the same 19 verbs come out,
and each of those four labels, added without a usage line, fails "every verb"
and names itself. A quoted label with a space inside, or an extglob, still
drops its line.

**Review 104.** Rev-1 found that the checks used each label as a regular
expression, so `sta.us)` and `status?)` passed as documented by the `status`
line, and `for v in $HELP_VERBS` expanded a glob such as `te*` against the
working directory. Both directions now read the lists line by line and compare
fixed strings with `grep -Fqx`. A name in the usage text is the first word of
a line indented by exactly two spaces. Two new specs feed the checks literal
lists: with the old checks one got ` test` where it expected
` sta.us status? te*`, and the other found nothing where it expected
` sta.us`. Both pass now. On the real `bin/omabackup`, `sta.us)`, `status?)`
and `te*)` now fail "every verb" and name themselves, every mutant above still
fails, and renaming `version` to `vers.on` in the usage text fails both
directions. The usage text names the same 16 verbs as before.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### Release 0.5.1 (2026-11-05)

Patch version. It carries the fix for the hash on the command line that the
marketplace review reported in `#13671` (PR #12), Corey Tyhurst's two spec
follow-ups (#13 and #14) and the README with new screenshots (#16).
`manifest.json` goes to 0.5.1.

**Screenshots.** The panel shot and `preview.png` come from the lab VM at
`~/VMs/hyprsession-lab`, not from this machine. In the guest the plugin is a
clone of GitHub at `8c79d3b` with only the manifest edited to 0.5.1, so the
Shell plugins group records it as URL, commit and patch instead of copying the
test fixtures that the deny-list refuses. The guest has a test repo with a
local remote, the timers installed, a script tracked under `scripts/bin` and
one file under age, so every group covers something. The panel has no `open`
command over IPC, so the shot clicks the bar icon through QMP.

**Marketplace.** `#13671` moves its target to the release commit and is
retitled `[Verify]: OmaBackup 0.5.1`, as `#12564` was.

**Review 108, on the notes.** Both reviewers found "This predates 0.5.0" wrong:
`_secrets_blob_flagged` came in with the `secrets` group in `c666429`, so only
0.5.0 had either case, and the PLAN's own "older than 0.5.0" above was the same
mistake. Rev-1 noted that a git blob id hashes `blob <size>`, a NUL and the
bytes, not the bytes alone; the notes now say only that the id can test guesses
the same way. Rev-2 asked for the summary to say the marketplace found only the
first case, for "the encrypted index's" to name the plaintext, for the README's
`sync` line to say "only if" like `help`, and for the thanks to credit Corey's
rewording of that line. Rev-2 also noted that the index build passes each
secret's live path to `jq` as an argument; that is a path, not a verifier, and
is left for after the release. Review 109 approved the corrected notes; rev-2
asked for the PLAN line on the blob id above to match, and for "describes
`sync` in full" to say only that `help` now lists verify among the steps.

Full suite on the release tree: **1788 passed, 0 failed**.

### Push failure specs drive a private GitHub remote (2026-11-20)

Contributed by Corey Tyhurst. Prepares the push trust record agreed in #15
(T89 Phase 1, item 2).

**The gap.** Seven `_push_github` failure specs pointed origin at
`https://example.invalid`, a host that is not GitHub, so the privacy gate
stepped aside. Once #15 refuses an unknown host before `git push`, five of them
would keep passing with nothing pushed.

**The change.** Each fixture drives a private `github.com` remote, answered by a
404 `curl` shim, and its fake `git` touches `git.pushes`. The five specs that
could not tell a refusal from the failure they test check that file.

**Specs.** With every one of the seven shims answering `200`, `destinations` --
**153 passed, 7 failed**: the five new lines and the sweep's and drain's own
proofs; every original assertion still passed. On this branch `destinations` --
**160 passed, 0 failed**. Full suite in a network-less Arch container -- **1792
passed, 2 failed**, against `main`'s **1787 passed, 2 failed** at `97aac67`
(VM golden image, title-row eliding). Not run on a live Omarchy session.

### The privacy gate reads the host git connects to (2026-11-20)

Contributed by Corey Tyhurst. A hole in the T89 Phase 1 gate, found by review
while writing the #15 feature.

**The bug.** `dest_github_slug` ended the authority at the first `/` and then
dropped everything up to the last `@`. Git, through curl, ends it at `/`, `?`
or `#`, so `https://evil.com?@github.com/o/r` was checked as `github.com/o/r`
and pushed to `evil.com`.

**The change.** A URL with `?`, `#` or `\` before its first `/` is refused
(status 2), so the gate skips that push and says so. Refused, not parsed a
second way, for the reason a `%`-encoded host is refused.

**Specs.** Five URLs beside the `%67ithub` specs; all five fail on `main`
(`destinations` -- **155 passed, 5 failed**). On this branch `destinations` --
**160 passed, 0 failed**. Full suite in a network-less Arch container -- **1790
passed, 4 failed**, against `main`'s **1787 passed, 2 failed** at `97aac67`;
the two extra are the load-flaky Config TUI Escape spec, which passes alone
(`config` -- **240 passed, 0 failed**). Not run on a live Omarchy session.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### The privacy gate and git's own URL parser (2026-11-26)

Review of the #19 merge (rounds omabackup-110 to 116) found more spellings where
git connects to a host that `dest_github_slug` read differently. Commits
`f79a85f`, `ac47c1c`, `6a5f923`, `b7e7bec` and `e610fe1`.

**What git does that the function did not.** For `ssh://` and `git://` URLs git
parses the URL itself: it url-decodes the whole URL once before it finds the end
of the host, strips `[` and `]` from host and userinfo, and looks for the two
characters `@[` in everything after the authority. A `helper::url` or an
unknown scheme goes to a `git-remote-<name>` helper, which does what it wants
with the argument; those are held to the same rules as a conservative guess,
not as a statement about the helper. `http(s)://` and `ftp(s)://` go to curl,
which ends the authority at `/ ? #`, skips extra slashes after the scheme,
normalizes a non-ASCII host name to ASCII (IDNA) and decodes user and password
only after it has split out the authority.

**The rules now.** Refused (status 2, the push is skipped and says so):
- a `%` in the authority of a URL git parses itself, and a `%` in the host for
  every scheme;
- a bracket in the authority that does not wrap a plain IPv6 literal;
- `@[` after the authority, in any spelling (`@%5b`, `%40[`, `%40%5b`), for the
  URLs git parses itself (`ssh://evil.com/x@[github.com]/o/r`); for a scp-like
  remote, which git copies without decoding, only the literal `@[`;
- an empty authority, except for a plain `file://` URL with no explicit helper
  (`https:///github.com/o/r` reaches github.com through curl);
- a non-ASCII host name, for every scheme.
A bracket or an `@` alone in a directory name (`archive[year]`, `team@year`) is
a path and is pushed to unchanged. `https://DOMAIN%5Cuser@host/...` keeps
working: curl splits the authority before it decodes the credentials.

**Still refused although legitimate, on purpose.** IPv6 with a zone id
(`[fe80::1%25eth0]`), a `%`-encoded userinfo in an `ssh://` URL, and a
non-ASCII (IDN) host name. Rare, and the refusal fails closed.

**Scope of the guarantee.** The gate classifies the effective URL that
`git remote get-url --push --all` prints. It does not resolve an ssh_config
alias, an IP literal of GitHub's (`git@140.82.121.4:o/r`), an explicit helper,
`core.sshCommand`, or an HTTP redirect, and push resolves `origin` again after
the probe. Binding probe and push to one resolved set is separate work, not
done here (rev-1, rounds 112 to 114, P2).

**Specs.** `destinations` -- **201 passed, 0 failed**. The 5 added in round 114
(2 non-ASCII hosts, 1 helper with an empty authority, 2 path controls with `@`)
fail against the library of `6a5f923`; the scp control with a literal
`%40%5B` in the path (round 115) fails against the library of `73694a4`; the
other 4 added in round 115 (3 refused URLs and the UTF-8 locale spec) are
regression cover that already passed. Measured in round 114 with the test file
of `6a5f923` (191 specs): `ac47c1c` fails 7, `f79a85f` fails 12, `main` fails 22
(the 5 from #19, the 14 bypass URLs and the 3 empty authorities). Full suite on
`e610fe1` -- **1835 passed, 0 failed**; rerun on the release tree before the tag.

### Push refuses a host that is not GitHub until it is accepted (2026-12-06)

Contributed by Corey Tyhurst. T89 Phase 1, item 2, as decided in #15.

**The gap.** The privacy gate skipped every push URL that was not GitHub, so a
NAS over SSH, a self-hosted forge or a lookalike host got every commit unasked.

**The change.** Origin naming a non-GitHub host is refused until `omabackup
remote accept` records its normalized fetch URL and complete pushurl set in
`push-trust.json` (state dir, 0600, `kind` per entry). Any change needs a new
accept. `dest_github_slug` and the new `dest_remote_normal` share one URL
split. A URL that cannot be read is gated. Local paths are not gated, the same
trust as a `dir` destination. `status --json` (`config.github.trust`) and
`verify` (group `remote`, never a failure) show the record by host only. An
IPv6 literal host is read to its closing bracket, so `git@[::1]:o/r` can be
accepted; #19's IPv6 and bracket-path controls now accept before they push.

**Specs.** 37 new `it` blocks. On `main`'s `bin` and `lib`, `destinations` --
**212 passed, 67 failed**. On this branch **279 passed, 0 failed**. Full suite
in a network-less Arch container -- **1866 passed, 47 failed**, against
`main`'s **1786 passed, 49 failed** at `19e7280`, same image. No new failing
name; the Escape TUI spec failed on `main` and passed here (timing). The rest
are no QEMU, no fonts, and 45 `vault` specs that age 1.4.0's default
post-quantum `age1pq1` recipients break on `main` too. Not run on a live
Omarchy session.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### Marketplace #13671 follow-up candidate (2026-12-10)

Secrets restore emits a plan ID for the encrypted index and contents, the
resolved destinations, and overwrite settings. Apply checks the full plan
before writing and uses the staged data checked in that run. Without force,
the final publish cannot replace an existing directory entry. Install now
preflights the configuration directories and unit ownership, refuses links
at unit destinations, and publishes rendered units by same-directory rename.
This candidate starts from the published 0.5.2 commit. Review, live validation,
and Marketplace submission remain separate steps.

### `secrets accept` takes post-quantum recipients (2026-12-06)

Contributed by Corey Tyhurst. A fix to the secrets group of 0.5.0.

**The gap.** Since age 1.4, `age-keygen` writes a post-quantum hybrid key
(`age1pq1`, 1959 characters) unless given `-pq=false`. `_secrets_recipients`
matched only the 58-character X25519 form, so `secrets accept` refused every
key a current age makes, and no secret could be synced. Under age 1.4.0, 45
`vault` specs fail on `main`.

**The change.** Both shapes are matched exactly; the length is checked apart
from the pattern, because a bound above 255 does not compile in a POSIX regex.
age will not encrypt to both kinds at once, so a mixed recipients file returns
5 and is refused at `accept` and at every sync with that reason, not with
age's error at the first sync. README "Secrets" and DESIGN.md section 6 say so.

**Specs.** 7 new: 4 fail on `main`, 3 are controls (two classic-key specs, and
a short post-quantum key that `main` refuses for the wrong reason). `vault` on
`main`'s `bin` and `lib` -- **82 passed, 49 failed**; on this branch **131
passed, 0 failed**. Full suite in a network-less Arch container with age
1.4.0 -- **1840 passed, 2 failed** (no QEMU, no fonts), against `main`'s
**1786 passed, 49 failed** at `19e7280`. Only tested with age 1.4.0. Not run on
a live Omarchy session.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

Round 117 identified three follow-ups. The plan now distinguishes creation
from replacement per entry, including when force is requested. The shared
ciphertext limit leaves room for large age recipient headers while the
plaintext limit remains 1 MiB. Unit installation also refuses empty templates
before any unit is replaced. Both restore actions use a bounded private copy
and require the approved ciphertext digest again immediately before writing.

Round 118 covered additional input handling. Restore checks the index header
on the bounded private copy and requires one top-level JSON value. The install
renderer now processes a final directive without a terminating newline. A
restore spec changes the source between the two reads in apply and checks
that the final digest comparison preserves the destination.

### Restoring on a new machine (2026-12-28)

Contributed by Corey Tyhurst. Documentation only.

**The gap.** The README had no restore walkthrough. A reinstall is where
people need one, and it has a trap: `install` enables the timers, the sync
unit runs `sync --commit`, and on a fresh machine pointed at the backup
repository the first sync commits the new defaults over the backup before
anything is restored.

**The change.** `docs/RESTORE.md` walks through a restore step by step: what
to write down first, installing the plugin without the timers, getting the
repository from a `dir` bundle or a `github` clone, preview, apply and undo,
the version-coupled groups held back outside the restore range (DESIGN.md
sections 12.2 and 12.3), plugins, the secrets group, the settings the backup
does not keep (destinations, `files.json`, `recipients.txt`), and turning
backups back on with a check that they work. The README keeps a short
section that points to it, the warning against running `install` first is
added to the Install section, and the install code block carries the same
warning as a comment.

**How it was tested.** Six rounds of a usability test in a container: ten
simulated personas per round (LLM agents, not people), each restoring a
fixture home from a USB-style `dir` destination or a `github` clone, scoring
ease and clarity out of 10. Some personas used secrets, one restored onto a
stubbed Omarchy 5, one restored only some groups. The text was revised after
each round and every command in it was run in the container before the next
round. Testers who reached 8 or more on both scores, by round: 0, 0, 2, 2, 4,
1 of 10; 7 of 10 rated ease 8 or more from round 4 on. The final text was cut
from that version by about a quarter of its words, with every command kept
byte for byte, and checked again by two personas, one with secrets and one on a stubbed
Omarchy 5: both restored everything and scored 8 on ease, 7 on clarity. Not run
on a live Omarchy session.

**Product findings from the test** (not changed here; listed in the PR):
the preview's suggested command drops `--groups` and `--into`; backups made
on Omarchy 5 still declare `supportedTargets` 3 and 4; `sync` reports success
when `files.json` is missing while `secrets/age` goes stale; the preview does
not mark new files apart from replaced ones; `recipients.txt` is not backed
up, so a recovery key can be dropped silently; `config destination add`
accepts a folder that does not exist.

No version bump and no `CHANGELOG.md` entry: left to the release commit.

### Restore preview: the suggested command keeps its options (2026-12-28)

Contributed by Corey Tyhurst.

**The bug.** The line a restore preview ends with ("nothing was written.
omabackup restore <file> --apply to do it") dropped `--groups` and `--into`
and did not quote the path. Pasting it after a `--groups` preview restored
every group; after `--into`, it wrote into the real home. Found by the
usability test of the restore walkthrough (PR 24).

**The fix.** `_restore_apply_hint` rebuilds the command from the same
options, quoting each argument with `printf %q` and shortening to `~/` only
when that does not change what a paste means.

**Evidence.** Four specs in `test/restore.test.sh` parse the suggested line
back through a shell: three fail on `main` (258 passed, 3 failed), all pass
with the fix (261 passed, 0 failed). Full suite 1954 passed, 2 failed, the
same two names as `main` at 7cdb7b3 (1950 passed, 2 failed: no display fonts,
no QEMU). The `docs/RESTORE.md` warning about the old line is replaced. Not run on a
live Omarchy session.
