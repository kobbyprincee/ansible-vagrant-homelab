# common

Baseline applied to every node.

- Installs base packages and enables `chronyd` and `firewalld`
- Maintains a marked block in `/etc/hosts` so every node resolves every other node by name
- Optional switch to force `dnf` to use IPv4 on hosts with broken IPv6 routing

| Variable | Default | Purpose |
|---|---|---|
| `common_packages` | `vim-enhanced`, `curl`, `chrony`, `firewalld` | Packages to install |
| `common_services` | `chronyd`, `firewalld` | Services to enable and start |
| `common_dnf_force_ipv4` | `false` | Write `ip_resolve=4` to `dnf.conf` |

Host names come from the inventory: each host needs a `lab_ip` variable.
