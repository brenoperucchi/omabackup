# Encrypted secrets

To restore a whole machine, follow the [restore walkthrough](RESTORE.md).

## Back up selected secrets

List the files you want to encrypt in `~/.config/omabackup/secrets/files.json`.

```json
{"schemaVersion":1,"files":[{"live":"~/.config/rclone/rclone.conf","name":"rclone.conf"}]}
```

Each entry must point to a regular file of at most 1 MiB. The list can contain up to 1,000 files. A file on this list must be excluded from any group that would also copy it in plain text. Each encrypted file and the encrypted index can be up to 32 MiB, including recipient headers.

Put the public recipients in `~/.config/omabackup/secrets/recipients.txt` and run `./bin/omabackup secrets accept`. Run `./bin/omabackup sync --commit` to save the encrypted files before you try the drill. Do this again after changing recipients. Store the matching private identities separately from the backup and keep a copy you can reach if the machine is lost. Only the listed secrets are encrypted by OmaBackup.

Post-quantum recipients (`age1pq1…`) require age 1.3 or newer. Age 1.4 makes post-quantum keys by default. If you are adding a key to a classic recipients file with age 1.4 or newer, use `age-keygen -pq=false`. Keep all recipients in the file of the same kind.

## Test and recover secrets

Run a drill with the identity you would use in a recovery. Test one identity per run. Then preview the restore and apply it with the plan ID shown in the preview.

```bash
./bin/omabackup secrets drill -i /path/to/identity.txt
./bin/omabackup secrets restore -i /path/to/identity.txt
./bin/omabackup secrets restore -i /path/to/identity.txt --apply --plan-id PLAN_ID
```

Use `--from /path/to/repo/secrets/age` on the preview and apply commands to select another Git checkout. If the plan changes, preview it again. To replace a differing file, pass `--force` on both the preview and apply commands. Restore writes to private directories under your home and refuses destinations inside the backup or covered by a group that copies files in plain text. An identity encrypted with `age -p` also works with `-i`. Age prompts for its passphrase.

## Recover secrets from a bundle

If all you have is a bundle you trust, extract its encrypted secrets into a new private directory. Use your installed copy of OmaBackup and the identity you saved separately.

```bash
recovery_dir="$(mktemp -d)"
tar --zstd -xf /path/to/backup.tar.zst -C "$recovery_dir" ./worktree/secrets/age

./bin/omabackup secrets restore -i /path/to/identity.txt \
  --from "$recovery_dir/worktree/secrets/age"
./bin/omabackup secrets restore -i /path/to/identity.txt \
  --from "$recovery_dir/worktree/secrets/age" --apply --plan-id PLAN_ID
```

Replace `PLAN_ID` with the ID printed by the preview.
