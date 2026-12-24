# webapp

Guestbook application: Flask served by Gunicorn behind nginx, reading and
writing the shared PostgreSQL database over verified TLS.

- Installs Python and creates the unprivileged `webapp` service account
- Installs pinned Python dependencies from PyPI into `/opt/webapp/venv`
- Writes the database connection settings to `/etc/webapp/config.json`
  (mode `0640`, `no_log`), with the password supplied by the vault
- Runs Gunicorn on `127.0.0.1:8000` under a hardened systemd unit
- Issues the node certificate through `tls_cert` (SANs: inventory hostname and
  lab IP) and reloads nginx if the certificate or key changes
- Manages `/etc/nginx/nginx.conf` so nginx serves HTTPS on 443 only and proxies
  `/` to Gunicorn; validates the config before reloading
- Removes the old plaintext HTTP firewalld rule and allows HTTPS only from the
  load balancer group
- Enables the SELinux `httpd_can_network_connect` boolean persistently, because
  the stock policy otherwise blocks nginx from proxying to `127.0.0.1:8000`
- Provides `/` (read entries), `POST /entries` (write an entry) and `/healthz`
  (database-aware health check used by HAProxy)

| Variable | Default | Purpose |
|---|---|---|
| `webapp_dir` | `/opt/webapp` | Application code and virtualenv |
| `webapp_config_dir` | `/etc/webapp` | Directory holding the secret config |
| `webapp_user` / `webapp_group` | `webapp` | Service account |
| `webapp_listen` | `127.0.0.1:8000` | Gunicorn bind address (loopback only) |
| `webapp_workers` | `2` | Gunicorn worker processes |
| `webapp_https_port` | `443` | nginx HTTPS listener (TLS only) |
| `webapp_cert_name` / `webapp_cert_dir` | `{{ inventory_hostname }}` / `/etc/pki/lab` | Node certificate name and directory |
| `webapp_firewall_source_group` | `loadbalancer` | Inventory group allowed to reach HTTPS |
| `webapp_db_host` / `webapp_db_port` | `db` / `5432` | Database endpoint |
| `webapp_db_name` / `webapp_db_user` | `appdb` / `appuser` | Database and role |
| `webapp_db_sslmode` | `verify-full` | TLS mode (hostname and CA verified) |
| `webapp_db_sslrootcert` | `/etc/pki/ca-trust/source/anchors/homelab-ca.crt` | Lab CA on the web node |
| `webapp_db_password` | none (required) | From `group_vars/web/vars.yml` via the vault |

The application is deliberately unauthenticated and has no CSRF protection or
rate limiting; it is suitable only for the private lab network.
