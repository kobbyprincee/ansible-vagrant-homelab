# web

nginx base configuration for the web tier.

- Installs and starts nginx, hides the server version, and opens HTTP in firewalld
- The `webapp` role replaces the default server with a reverse proxy to the
  guestbook application

| Variable | Default | Purpose |
|---|---|---|
| `web_package` / `web_service` | `nginx` | Package and service name |
| `web_firewalld_service` | `http` | firewalld service to open |
| `web_server_tokens` | `"off"` | nginx `server_tokens` setting |
