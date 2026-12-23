# postgresql_backup

Scheduled logical backups of the application database, plus a scheduled restore test that proves the backups work.

## What it installs on the database host

| Item | Purpose |
|---|---|
| `/usr/local/sbin/pg-backup` | Dumps the database (`pg_dump`, custom format) and the cluster roles (`pg_dumpall --globals-only`), verifies the archive, writes a checksum, applies retention |
| `/usr/local/sbin/pg-restore-test` | Restores the newest backup into a scratch database, checks it, drops it again |
| `pg-backup.service` / `.timer` | Oneshot job and its daily schedule (`Persistent=true`, so a missed run happens at next boot) |
| `pg-restore-test.service` / `.timer` | Oneshot job and its weekly schedule |
| `backup_canary` table | A token is written before each dump; the restore test must find that exact token in the restored copy |
| `/var/backups/postgresql` | Backup sets, mode 0750, files 0600, owned by `postgres` |

A backup set is four files with the same timestamp: `.dump`, `.globals.sql`, `.canary` and a `.dump.sha256` marker. The marker is written last, so a set without it is incomplete and is never used.

## Metrics (node_exporter textfile collector)

`pg_backup_last_attempt_success`, `pg_backup_last_success_timestamp_seconds`, `pg_backup_last_size_bytes`, `pg_backup_sets`, `pg_backup_duration_seconds`, and the `pg_restore_test_*` equivalents. Prometheus alert rules: `PostgresBackupFailed`, `PostgresBackupStale`, `PostgresRestoreTestFailed`, `PostgresRestoreTestStale`.

## Variables

| Variable | Default | Purpose |
|---|---|---|
| `postgresql_backup_db_name` | `appdb` | Database to back up (match `postgresql_db_name`) |
| `postgresql_backup_dir` | `/var/backups/postgresql` | Where backup sets live |
| `postgresql_backup_keep` | `14` | Complete sets to keep |
| `postgresql_backup_schedule` | `*-*-* 02:30:00` | Backup time (systemd calendar syntax) |
| `postgresql_backup_restore_test_schedule` | `Sun *-*-* 03:30:00` | Restore test time |
| `postgresql_backup_required_tables` | `backup_canary` | Tables that must exist in every restored copy; add your application tables |
| `postgresql_backup_textfile_dir` | `/var/lib/node_exporter/textfile` | Where metrics are written |

## Run it by hand

```bash
sudo systemctl start pg-backup.service        # take a backup now
sudo systemctl start pg-restore-test.service  # test the newest backup now
journalctl -u pg-backup -u pg-restore-test -n 30 --no-pager
systemctl list-timers 'pg-*'
```

## Restore for real

```bash
# into a rebuilt database (objects are dropped and recreated):
sudo -u postgres pg_restore --clean --if-exists --no-owner --exit-on-error \
  --dbname=appdb /var/backups/postgresql/appdb-<timestamp>.dump
# lost roles too? replay the globals file first:
sudo -u postgres psql -f /var/backups/postgresql/appdb-<timestamp>.globals.sql
```

## Limits

- Backups live on the same VM as the database. They protect against mistakes (dropped table, bad migration), not against losing the VM or its disk. Copy them off the host.
- The globals file contains password hashes. Treat the backup directory as sensitive.
- `pg_dump` is a logical snapshot taken at one moment. It does not give point-in-time recovery; that needs WAL archiving (for example pgBackRest).
