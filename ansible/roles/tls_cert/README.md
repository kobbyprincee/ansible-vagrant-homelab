# tls_cert

Issues a TLS certificate for the calling host from a private lab CA.

1. On the control node (once): creates a passphrase-protected CA key and a self-signed CA certificate
2. On the target: generates the private key locally, so it never leaves the host
3. Builds a signing request with DNS and IP subject alternative names
4. Signs it on the control node and installs the certificate
5. Sets the fact `tls_cert_changed` so callers can restart their service only when needed

An existing valid certificate is kept, so re-runs change nothing. Set `tls_cert_force: true` to re-issue.

| Variable | Default | Purpose |
|---|---|---|
| `tls_cert_name` | inventory hostname | File name stem for the key and certificate |
| `tls_cert_dir` | `/etc/pki/lab` | Where the files go |
| `tls_cert_owner` / `tls_cert_group` | `root` | Ownership of the files |
| `tls_cert_dns_names` / `tls_cert_ip_addresses` | host name / `lab_ip` | Subject alternative names |
| `tls_cert_days` | `365` | Certificate lifetime |
| `tls_cert_force` | `false` | Re-issue even if the current certificate is valid |

Also required, from group variables: `tls_ca_dir` and `tls_ca_passphrase`.
See `defaults/main.yml` for the complete list.
