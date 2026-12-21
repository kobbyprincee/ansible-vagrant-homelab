# Ansible + Vagrant Homelab: a load-balanced web tier with a TLS-secured database

[![lint](https://github.com/kobbyprincee/ansible-vagrant-homelab/actions/workflows/lint.yml/badge.svg)](https://github.com/kobbyprincee/ansible-vagrant-lb-web.git/actions/workflows/lint.yml)

A four-node environment that runs on one laptop and is built entirely as code.
Vagrant creates the virtual machines on KVM/libvirt, and Ansible configures them
into a load-balanced web tier in front of a PostgreSQL database. Every link in
the chain is encrypted and every secret is kept out of the repository.

> **Status:** a learning lab, not a production system. It exists to practise
> infrastructure as code, configuration management, secrets handling and TLS on
> RHEL-family Linux (Rocky Linux).

## Architecture

```mermaid
flowchart LR
  client([Client]) -->|HTTPS 443| lb
  subgraph lab["Private network 192.168.60.0/24"]
    lb["lb<br/>HAProxy, TLS termination"]
    web1["web1<br/>nginx"]
    web2["web2<br/>nginx"]
    db[("db<br/>PostgreSQL 16<br/>hostssl only")]
  end
  lb -->|HTTP, round robin| web1
  lb -->|HTTP, round robin| web2
  web1 -->|TLS verify-full| db
  web2 -->|TLS verify-full| db
```

| Node | IP | Role |
|---|---|---|
| `lb` | 192.168.60.10 | HAProxy: HTTPS termination, HTTP to HTTPS redirect, round-robin balancing with health checks |
| `web1`, `web2` | 192.168.60.11, .12 | nginx serving a page that identifies the node |
| `db` | 192.168.60.13 | PostgreSQL, reachable only from the web nodes, only over TLS |

## What this demonstrates

| Area | How it is shown here |
|---|---|
| Infrastructure as code | A multi-machine `Vagrantfile` generates VMs, networking and the Ansible inventory from one data structure |
| Configuration management | Five Ansible roles (`common`, `web`, `haproxy`, `postgresql`, `tls_cert`) with documented defaults; the play in `site.yml` reads as a table of contents |
| Idempotency | Re-running the playbook is safe; handlers restart or reload services only when their configuration actually changed |
| Secrets management | Ansible Vault for the database password and CA passphrase; `no_log` on tasks that touch them; no real secrets in the repository |
| PKI and TLS | A private CA is generated on the control node; each server creates its own private key and sends only a signing request, so keys never travel; certificates can be renewed without touching anything else |
| Defence in depth | `listen_addresses` limited to the lab network, one firewalld rich rule per allowed client, and `pg_hba.conf` entries scoped to one user, one database and `hostssl` |
| Quality gates | `ansible-lint` at the strictest (`production`) profile and a secret scanner run on every push and pull request |
| RHEL-family tooling | Rocky Linux guests, `dnf` module streams, firewalld, systemd |

## Security design

- **No secrets in git.** `vault.yml` files are git-ignored; only `vault.yml.example` templates are committed. The CA private key and vault password stay on the control machine.
- **TLS everywhere on the path that matters.** Browser to HAProxy uses TLS 1.2 or newer. Web nodes verify the database certificate (`sslmode=verify-full`). Plaintext database connections are rejected by `hostssl`.
- **Least privilege.** The load balancer cannot reach the database port at all. Only the web nodes can.
- **Fail loudly.** The PostgreSQL role refuses to run without a vault-supplied password of at least 12 characters.

## Repository layout

```
.
├── Vagrantfile                  # four VMs + Ansible provisioner wiring
├── ansible.cfg                  # project defaults (inventory, vault file, roles path)
├── .ansible-lint                # linter configuration (profile: production)
├── requirements-dev.txt         # pinned linter version
├── ansible/
│   ├── site.yml                 # which role runs on which group
│   ├── requirements.yml         # Ansible collections used
│   ├── group_vars/              # environment settings and vault templates
│   └── roles/
│       ├── common/              # baseline packages, services, host names
│       ├── web/                 # nginx
│       ├── haproxy/             # load balancer and HTTPS
│       ├── postgresql/          # database, access control, TLS
│       └── tls_cert/            # issues certificates from the lab CA
├── scripts/public-audit.sh      # checks the repo is safe to publish
└── .github/workflows/lint.yml   # CI: ansible-lint and secret scanning
```

## Quick start

**Prerequisites:** a Linux host with KVM and libvirt (developed on Rocky Linux 10),
Vagrant 2.4 with the `vagrant-libvirt` plugin, and `ansible-core` 2.16.

```bash
git clone https://github.com/kobbyprincee/ansible-vagrant-homelab.git
cd ansible-vagrant-homelab

# 1. Base box (the official Rocky 9 libvirt image) and collections
curl -LO https://dl.rockylinux.org/pub/rocky/9/images/x86_64/Rocky-9-Vagrant-Libvirt.latest.x86_64.vagrant.libvirt.box
vagrant box add --name rocky9-local --provider libvirt ./Rocky-9-Vagrant-Libvirt.latest.x86_64.vagrant.libvirt.box
ansible-galaxy collection install -r ansible/requirements.yml

# 2. Secrets: these are NOT in the repository, you create your own
openssl rand -base64 32 > .vault_pass && chmod 600 .vault_pass
cp ansible/group_vars/all/vault.yml.example      ansible/group_vars/all/vault.yml
cp ansible/group_vars/database/vault.yml.example ansible/group_vars/database/vault.yml
# edit both files and replace CHANGE_ME with random values, then encrypt them:
ansible-vault encrypt ansible/group_vars/all/vault.yml ansible/group_vars/database/vault.yml

# 3. Build everything (Vagrant runs the Ansible playbook at the end)
vagrant up --provider=libvirt
```

### Verify it works

```bash
# HTTPS, verified against the lab CA: responses alternate between web1 and web2
for i in 1 2 3 4; do curl -s --cacert pki/ca/ca.crt https://192.168.60.10; done

# Plain HTTP is redirected
curl -sI http://192.168.60.10 | head -3

# The web tier reaches the database over verified TLS
PW=$(ansible-vault view ansible/group_vars/database/vault.yml | awk -F'"' '/vault_postgresql_db_password/{print $2}')
vagrant ssh web1 -c "sudo dnf install -y postgresql >/dev/null 2>&1; \
  PGPASSWORD='$PW' psql 'host=db dbname=appdb user=appuser sslmode=verify-full sslrootcert=/etc/pki/ca-trust/source/anchors/homelab-ca.crt' \
  -c 'select ssl, version from pg_stat_ssl where pid = pg_backend_pid();'"

# Re-running changes nothing
vagrant provision
```

## Continuous integration

Every push and pull request runs two jobs: **ansible-lint** (profile `production`,
version pinned in `requirements-dev.txt`) and **gitleaks** over the full git
history. CI never has access to any real secret; the vault files are excluded
from linting and a placeholder password file satisfies `ansible.cfg`.

## Lessons learned

Problems met while building this, and what fixed them:

| Symptom | Cause and fix |
|---|---|
| Official `rockylinux/9` box returns 404 | The Vagrant Cloud entry pointed at a moved file. Download the box directly from `dl.rockylinux.org` and add it under a local name |
| `domain configuration does not support video model 'cirrus'` | Newer QEMU dropped that default. Set `lv.video_type = 'virtio'` in the libvirt provider block |
| VMs cannot reach the internet while Docker runs on the host | Docker sets the iptables `FORWARD` policy to `DROP`. Allow `virbr+` traffic in the `DOCKER-USER` chain |
| HAProxy rejects its config: `No Private Key found in ...crt.key` | HAProxy looks for the key at `<cert file>.key`. A symlink next to the certificate fixes it, and config validation (`validate:`) stopped the bad config from reaching the running service |
| `verify-full` failed when connecting to the database by IP | Connecting by DNS name works with any client version, so the `common` role maintains `/etc/hosts` entries for every node |
| Roles that silently did nothing | Scaffolded files were left as placeholders. `ansible-lint` in CI now guards against this class of mistake |

## Roadmap

- Role tests with Molecule
- Scheduled `pg_dump` backups with a tested restore
- Re-encrypt the HAProxy-to-nginx hop
- Monitoring with Prometheus and node_exporter

## About

Built by William Kwabena Akoto as hands-on practice with DevOps tooling on RHEL-family Linux.
Contact: [LinkedIn](https://www.linkedin.com/in/william-kwabena-akoto-07ab68218/) · [Email](akotowilliam92@gmail.com)

Released under the [MIT License](LICENSE).
