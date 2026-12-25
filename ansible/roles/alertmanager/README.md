# alertmanager

Prometheus Alertmanager for routing firing and resolved alerts from the lab
rules to a notification receiver.

- Downloads a **pinned** Alertmanager release and verifies its sha256
- Routes critical alerts every hour and warnings every 4 hours, grouped by
  `alertname` and `host`; suppresses secondary alerts for a host that is down
- Sends notifications to a webhook and includes resolved notifications
- Validates the configuration with `amtool check-config` before installing it
- Runs a small local webhook sink on `127.0.0.1:9095` (default receiver) that
  logs each notification to journald as `alert-sink.service`
- UI/API listens on the lab address only; firewalld allows the lab network

| Variable | Default | Purpose |
|---|---|---|
| `alertmanager_version` / `alertmanager_sha256` | pinned 0.35.1 | Release to install and its checksum |
| `alertmanager_port` | `9093` (`monitoring_alertmanager_port`) | UI and API port |
| `alertmanager_allowed_cidrs` | `192.168.60.0/24` | Networks allowed to reach the UI |
| `alertmanager_group_by` | `alertname`, `host` | Alert grouping labels |
| `alertmanager_group_wait` / `group_interval` / `repeat_interval` | `30s` / `5m` / `4h` | Notification timing |
| `alertmanager_webhook_sink_enabled` | `true` | Run the local sink on `mon` |
| `alertmanager_webhook_sink_port` | `9095` | Loopback port of the sink |

The webhook destination comes from `alertmanager_webhook_url` in
`group_vars/all/vars.yml`. By default it points at the local sink; set
`vault_alert_webhook_url` in the vault to send notifications to an external
URL instead.

Check delivered notifications with:

```bash
vagrant ssh mon -c "sudo journalctl -u alert-sink -n 30 --no-pager"
```
