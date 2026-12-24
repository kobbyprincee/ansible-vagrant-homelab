# web

nginx base configuration for the web tier.

- Installs and starts nginx and hides the server version
- The `webapp` role issues the node certificate, replaces the default server
  with a TLS-only reverse proxy to the guestbook application, and manages the
  firewall rule that allows HTTPS from the load balancer only

| Variable | Default | Purpose |
|---|---|---|
| `web_package` / `web_service` | `nginx` | Package and service name |
| `web_server_tokens` | `"off"` | nginx `server_tokens` setting |
