# haproxy

Load balancer with HTTPS termination.

- Issues its certificate through the `tls_cert` role and installs HAProxy
- Port 80 redirects to HTTPS; port 443 terminates TLS (minimum TLS 1.2)
- Re-encrypts the backend hop: connects to each web node over TLS on port 443,
  verifies the web certificate against the lab CA and the expected hostname
  (`verify required`, `verifyhost`, SNI), with TLS 1.2 as the minimum
- Balances across every host in the backend inventory group, with HTTP health
  checks against `/healthz` that follow TLS → nginx → Gunicorn → PostgreSQL
  (`fall 3`, `rise 2`, 2s interval), so a node with a broken TLS setup, app or
  database connection is removed from rotation
- Validates the configuration before installing it, and restarts only on change

| Variable | Default | Purpose |
|---|---|---|
| `haproxy_https_enabled` | `true` | Turn HTTPS on or off |
| `haproxy_frontend_port` / `haproxy_https_port` | `80` / `443` | Listening ports |
| `haproxy_backend_group` | `web` | Inventory group to balance across |
| `haproxy_backend_port` | `443` | Backend port |
| `haproxy_backend_ca_file` | `/etc/pki/ca-trust/source/anchors/homelab-ca.crt` | CA used to verify the web certificate |
| `haproxy_backend_min_tls` | `TLSv1.2` | Minimum backend TLS version |
| `haproxy_balance` | `roundrobin` | Balancing algorithm |
| `haproxy_cert_name` / `haproxy_cert_dir` | `lb` / `/etc/haproxy/certs` | Certificate name and directory |

Backend hosts need a `lab_ip` variable whose certificate SAN includes the
inventory hostname. The lab CA must be trusted on `lb` (installed by the trust
play) and web nodes must serve TLS.
