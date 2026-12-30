# Backup groups and verification

The [default manifest](../groups.default.json) lists the paths each group covers and records deliberate exclusions. A custom manifest can be selected with `OMABACKUP_GROUPS`.

| Mode | How OmaBackup gets the data |
| --- | --- |
| `link` | Covers paths intended to link into the backup repository. Symlinks are saved as links. |
| `copy` | Stages a copy of a file or directory. Some paths only include entries already tracked in the backup repository. |
| `gen` | Generates an inventory, such as the package or enabled user unit list. |
| `triple` | Records a plugin's upstream URL and commit, adds a patch for local changes when available, or copies a plugin without a remote. |
| `age` | Encrypts the files you list in the secrets settings. |

The `coupled` flag marks files subject to the restore version range.

## What verification checks

The Hyprland probe starts with the Lua entry point from the compositor log when available. It follows the Lua modules it can resolve, including modules shipped with the system, and reports user files outside the declared groups and exclusions. Without a live entry point, it reports that it used a fallback. To confirm a file was saved, check the commit or bundle itself. A matching manifest path can still be ignored by Git.

If verification names a Lua file outside every group, check whether the file belongs in your backup. Add the path to an appropriate group or record a deliberate exclusion, then run `verify` again.

## What sync and push check

`sync` collects files into staging and runs the deny-list scan before writing them to the backup repository. It checks coverage before committing. With `--commit`, OmaBackup also scans the proposed Git commit before moving a branch. The staging scan sees files before Git clean filters run.

`push` checks Git history before sending data. The GitHub destination also checks public visibility. For encrypted recovery, declare the files in the [secrets group](secrets.md#back-up-selected-secrets).

See the [design](DESIGN.md), [development plan](PLAN.md), and [project background](CONTEXT.md) for implementation details.
