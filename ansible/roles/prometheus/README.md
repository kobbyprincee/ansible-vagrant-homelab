# prometheus

Prometheus server that scrapes node_exporter on every node and evaluates alert rules.

- Downloads a **pinned** release and verifies its sha256 before unpacking
- Configuration and rules are checked with `promtool` before they are installed, so a typo cannot reach the running service
- Scrape targets are generated from the inventory: one target per host, labelled with `host` and `role`
- Sends firing and resolved alerts to Alertmanager on the monitoring host
  (`monitoring_alertmanager_port`) using a validated `alerting` configuration
- The web UI listens on the lab address only; firewalld allows it from the lab network
- Retention is limited by both time and size so the data cannot fill the disk

| Variable | Default | Purpose |
|---|---|---|
| `prometheus_version` / `prometheus_sha256` | pinned | Release to install and its checksum. Change both together |
| `prometheus_port` | `9090` | UI and API port |
| `prometheus_allowed_cidrs` | `192.168.60.0/24` | Networks allowed to reach the UI |
| `prometheus_scrape_interval` | `15s` | Scrape and rule evaluation interval |
| `prometheus_retention_time` / `prometheus_retention_size` | `7d` / `2GB` | Data retention limits |
| `prometheus_scrape_groups` | loadbalancer, web, database, monitoring | Inventory groups to scrape |

Alert rules live in `files/lab-alerts.rules`: InstanceDown, ServiceNotActive, HighCpuUsage,
LowMemory and DiskSpaceLow. There is no authentication or TLS on the UI, which is acceptable
only because it is reachable from the private lab network alone.
