# node_exporter

Exposes host metrics (CPU, memory, disk, network, selected systemd units) for Prometheus.

- Downloads a **pinned** release and verifies its sha256 before unpacking
- Runs as a dedicated unprivileged user under systemd
- Listens on the host's lab address only, not on every interface
- firewalld allows the metrics port only from hosts in the `monitoring` group
- Exports the state of selected systemd units (nginx, haproxy, postgresql, chronyd, firewalld)
- Enables the textfile collector, so scheduled jobs (such as the database backups) can publish their own metrics

| Variable | Default | Purpose |
|---|---|---|
| `node_exporter_version` / `node_exporter_sha256` | pinned | Release to install and its checksum. Change both together |
| `node_exporter_port` | `9100` | From `monitoring_node_exporter_port` in group_vars, if set |
| `node_exporter_listen_address` | `lab_ip` | Address to bind |
| `node_exporter_allowed_group` | `monitoring` | Inventory group allowed to scrape |
| `node_exporter_textfile_dir` | `/var/lib/node_exporter/textfile` | Where jobs drop `*.prom` metric files |
| `node_exporter_textfile_owner` | `root` | Owner of that directory; the database host uses `postgres` |
| `node_exporter_systemd_units` | nginx, haproxy, postgresql, chronyd, firewalld | Units whose state is exported (regex) |

Every host needs a `lab_ip` variable. To upgrade, take the new version and its sha256 from the
release's `sha256sums.txt`, update both variables, and re-run the play.
