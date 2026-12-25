# grafana

Grafana OSS with a provisioned Prometheus datasource and dashboards managed
from this repository.

- Downloads a **pinned** Grafana OSS release and verifies its sha256
- Runs as the unprivileged `grafana` service account on the lab address only
- Sets the admin password from Ansible Vault through a `0640` config file
  (`no_log`); disables anonymous access, sign-up, update checks and reporting
- Provisions the Prometheus datasource (`http://<lab_ip>:9090`)
- Provisions dashboards from `files/dashboards/*.json` into the **Homelab**
  folder; dashboard edits in the UI are disabled
- Opens port 3000 to the lab network only

| Variable | Default | Purpose |
|---|---|---|
| `grafana_version` / `grafana_sha256` | pinned 13.4.1 | Release to install and its checksum |
| `grafana_port` | `3000` (`monitoring_grafana_port`) | UI port |
| `grafana_listen_address` | `{{ lab_ip }}` | Listen address (lab IP only) |
| `grafana_allowed_cidrs` | `192.168.60.0/24` | Networks allowed to reach the UI |
| `grafana_admin_user` | `admin` | Built-in admin username |
| `grafana_admin_password` | from the vault | Admin password (minimum 12 chars) |
| `grafana_prometheus_url` | `http://{{ lab_ip }}:{{ monitoring_prometheus_port }}` | Provisioned datasource URL |

Dashboards live in `files/dashboards/`: `lab-overview.json` (hosts up, CPU,
memory, disk and systemd units) and `backup-health.json` (backup and restore
test success/age).

Log in at `http://192.168.60.14:3000/` as `admin` with the vault password.
