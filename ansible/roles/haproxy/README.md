# haproxy

Load balancer with HTTPS termination.

- Issues its certificate through the `tls_cert` role and installs HAProxy
- Port 80 redirects to HTTPS; port 443 terminates TLS (minimum TLS 1.2)
- Balances across every host in the backend inventory group, with HTTP health
  checks against `/healthz` that follow nginx → Gunicorn → PostgreSQL
  (`fall 3`, `rise 2`, 2s interval), so a node with a broken app or database
  connection is removed from rotation
- Validates the configuration before installing it, and restarts only on change

| Variable | Default | Purpose |
|---|---|---|
| `haproxy_https_enabled` | `true` | Turn HTTPS on or off |
| `haproxy_frontend_port` / `haproxy_https_port` | `80` / `443` | Listening ports |
| `haproxy_backend_group` | `web` | Inventory group to balance across |
| `haproxy_backend_port` | `80` | Backend port |
| `haproxy_balance` | `roundrobin` | Balancing algorithm |
| `haproxy_cert_name` / `haproxy_cert_dir` | `lb` / `/etc/haproxy/certs` | Certificate name and directory |

Backend hosts need a `lab_ip` variable. The lab CA must exist (created by `tls_cert`).
