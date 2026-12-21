# web

nginx web server.

- Installs and starts nginx, hides the server version, and opens HTTP in firewalld
- Deploys a page that names the node, so load balancing is visible
- Reloads nginx only when its configuration changes (handler)

| Variable | Default | Purpose |
|---|---|---|
| `web_package` / `web_service` | `nginx` | Package and service name |
| `web_document_root` | `/usr/share/nginx/html` | Where the page is written |
| `web_firewalld_service` | `http` | firewalld service to open |
| `web_server_tokens` | `"off"` | nginx `server_tokens` setting |
