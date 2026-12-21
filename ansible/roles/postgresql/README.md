# postgresql

PostgreSQL server with restricted access and TLS.

- Installs a chosen AppStream module stream and initialises the cluster
- Listens only on localhost and the host's lab address
- `pg_hba.conf` allows one user to one database, from the web nodes only, using `hostssl` and `scram-sha-256`
- firewalld allows the database port only from those nodes
- Refuses to run unless `postgresql_db_password` is supplied and at least 12 characters long

| Variable | Default | Purpose |
|---|---|---|
| `postgresql_db_password` | none (required) | Application user password, supplied from Ansible Vault |
| `postgresql_stream` | `"16"` | AppStream module stream |
| `postgresql_db_name` / `postgresql_db_user` | `appdb` / `appuser` | Database and owner |
| `postgresql_allowed_group` | `web` | Inventory group allowed to connect |
| `postgresql_tls_enabled` | `true` | Enable TLS |
| `postgresql_require_tls` | `true` | `hostssl` (TLS required) instead of `host` |
| `postgresql_cert_name` / `postgresql_tls_dir` | `db` / `/var/lib/pgsql/tls` | Certificate name and directory |
