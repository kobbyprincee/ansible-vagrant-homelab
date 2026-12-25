# Ansible + Vagrant Homelab: a load-balanced, TLS-secured web tier in front of PostgreSQL

[![lint](https://github.com/kobbyprincee/ansible-vagrant-homelab/actions/workflows/lint.yml/badge.svg)](https://github.com/kobbyprincee/ansible-vagrant-homelab/actions/workflows/lint.yml)

A five-node environment that runs on one laptop and is built entirely as code.
Vagrant creates the virtual machines on KVM/libvirt, and Ansible configures them
into a load-balanced web tier running a real guestbook application that reads and
writes a PostgreSQL database over verified TLS, with Prometheus, Alertmanager and
Grafana monitoring every node and scheduled database backups that are tested by
restoring them. Both the
client-to-load-balancer and load-balancer-to-nginx hops use TLS, the web tier
verifies the database certificate, and every secret is kept out of the repository.

> **Status:** a learning lab, not a production system. It exists to practise
> infrastructure as code, configuration management, secrets handling, TLS,
> monitoring, and backup and recovery on RHEL-family Linux (Rocky Linux).

## Architecture

```mermaid
flowchart LR
  client([Client]) -->|HTTPS 443| lb
  subgraph lab["Private network 192.168.60.0/24"]
    lb["lb<br/>HAProxy, TLS termination + re-encryption"]
    web1["web1<br/>nginx (TLS) → Gunicorn/Flask"]
    web2["web2<br/>nginx (TLS) → Gunicorn/Flask"]
    db[("db<br/>PostgreSQL 16<br/>hostssl only")]
    mon["mon<br/>Prometheus · Alertmanager · Grafana"]
  end
  lb -->|"HTTPS, verify-full, round robin"| web1
  lb -->|"HTTPS, verify-full, round robin"| web2
  web1 -->|"guestbook app, TLS verify-full"| db
  web2 -->|"guestbook app, TLS verify-full"| db
  mon -.->|"scrapes node_exporter :9100"| lb & web1 & web2 & db
```

| Node | IP | Role |
|---|---|---|
| `lb` | 192.168.60.10 | HAProxy: HTTPS termination, HTTP to HTTPS redirect, round-robin balancing with `/healthz` checks, and verified TLS (CA + hostname + SNI) to the web nodes |
| `web1`, `web2` | 192.168.60.11, .12 | nginx serving HTTPS on 443 (lab-CA certificate; reachable only from `lb`) and proxying to the Gunicorn/Flask guestbook, which reads and writes PostgreSQL; page identifies the node |
| `db` | 192.168.60.13 | PostgreSQL, reachable only from the web nodes, only over TLS; daily `pg_dump` backups with a weekly restore test |
| `mon` | 192.168.60.14 | Prometheus (UI `:9090`) with alert rules; Alertmanager (`:9093`) routing notifications to a webhook (local sink by default); Grafana (`:3000`) with a provisioned Prometheus datasource and dashboards. Prometheus scrapes node_exporter on every node, itself included |

`node_exporter` runs on all five nodes, listens on each node's lab address only, and
accepts connections only from `mon`.

## What this demonstrates

| Area | How it is shown here |
|---|---|
| Infrastructure as code | A multi-machine `Vagrantfile` generates VMs, networking and the Ansible inventory from one data structure |
| Configuration management | Eleven Ansible roles (`common`, `web`, `webapp`, `haproxy`, `postgresql`, `tls_cert`, `node_exporter`, `prometheus`, `alertmanager`, `grafana`, `postgresql_backup`) with documented defaults; the play in `site.yml` reads as a table of contents |
| Idempotency | Re-running the playbook is safe; handlers restart or reload services only when their configuration actually changed |
| Secrets management | Ansible Vault for the database password and CA passphrase; `no_log` on tasks that touch them; no real secrets in the repository |
| PKI and TLS | A private CA is generated on the control node; each server creates its own private key and sends only a signing request, so keys never travel; certificates can be renewed without touching anything else. The client-to-HAProxy hop and the HAProxy-to-nginx hop both use TLS 1.2 or newer; HAProxy re-encrypts and verifies each web node's certificate (`verifyhost` + SNI) |
| Defence in depth | `listen_addresses` limited to the lab network, web nodes accept HTTPS only from `lb`, one firewalld rich rule per allowed client, and `pg_hba.conf` entries scoped to one user, one database and `hostssl` |
| End-to-end application | Guestbook on both web nodes (Flask + Gunicorn in a pinned virtualenv behind TLS nginx); data is written to and read from shared PostgreSQL, so both nodes show the same entries and each page names the node that served it. HAProxy health-checks `/healthz`, which exercises TLS → nginx → Gunicorn → PostgreSQL |
| Observability | Prometheus scrapes every node through node_exporter; alert rules cover availability, services, CPU, memory and disk; configuration is validated with `promtool` before deployment; release downloads are pinned and checksum-verified |
| Alerting and dashboards | Prometheus sends firing and resolved alerts to Alertmanager, which routes them by severity to a webhook (a local sink on `mon` by default, configurable through the vault), with grouping, repeat intervals and inhibition; Grafana provisions its Prometheus datasource and dashboards from JSON files in the repository |
| Backup and recovery | Scheduled `pg_dump` backups on systemd timers, checksummed and retention-managed; an automated restore test that must find a random canary token in the restored copy; metrics and alerts for failed or stale backups; a documented disaster-recovery drill |
| Quality gates | `ansible-lint` at the strictest (`production`) profile and a secret scanner run on every push and pull request |
| RHEL-family tooling | Rocky Linux guests, `dnf` module streams, firewalld, systemd units, timers and sandboxing |

## Security design

- **No secrets in git.** `vault.yml` files are git-ignored; only `vault.yml.example` templates are committed. The CA private key and vault password stay on the control machine.
- **TLS on every external hop.** Browser to HAProxy uses TLS 1.2 or newer; HTTP on port 80 only redirects to HTTPS. HAProxy re-encrypts to nginx over TLS, verifies the web node certificate against the lab CA and checks the expected hostname (`verifyhost`, SNI `web1`/`web2`); the web nodes listen only on 443 and accept connections only from the load balancer. Web nodes verify the database certificate (`sslmode=verify-full`) and plaintext database connections are rejected by `hostssl`. Only the nginx-to-Gunicorn loopback hop on `127.0.0.1` and the node_exporter/Prometheus metrics endpoints remain plain HTTP inside the private lab network.
- **Least privilege.** The load balancer cannot reach the database port at all. Only the web nodes can. Only the monitoring node can read the exporter ports.
- **Monitoring is not exposed.** Exporters, Prometheus, Alertmanager and Grafana listen on lab addresses only; firewalld allows the UI ports from the lab network alone. Prometheus and Alertmanager have no authentication, which is acceptable only because the network is private. Grafana requires a login: its admin password comes from the vault (stored in a `0640` config file, never logged), anonymous access and sign-up are disabled, and its dashboards are provisioned read-only from git. Release downloads for Prometheus, node_exporter, Alertmanager and Grafana are pinned and checksum-verified.
- **The app is a lab demo, not an internet service.** It uses parameterized SQL and Jinja auto-escaping, runs as an unprivileged sandboxed service on loopback behind nginx, and keeps its database password in a `0640` config file readable only by that service and root. It has no authentication, CSRF protection or rate limiting, so the guestbook must stay on the private lab network.
- **Pinned, verified downloads.** Prometheus and node_exporter are installed from pinned releases whose sha256 is checked before unpacking.
- **Backups are checked, not assumed.** Every backup set is checksummed, and a weekly job restores the newest one into a scratch database and verifies it. Backup files are private to the `postgres` user (mode 0600 in a 0750 directory) and the jobs run sandboxed. They are stored on the database VM itself, so copying them off the host is on the roadmap.
- **Fail loudly.** The PostgreSQL role refuses to run without a vault-supplied password of at least 12 characters, and Prometheus configuration and rules are checked with `promtool` before they are installed.

## Repository layout

```
.
├── Vagrantfile                  # five VMs + Ansible provisioner wiring
├── ansible.cfg                  # project defaults (inventory, vault file, roles path)
├── .ansible-lint                # linter configuration (profile: production)
├── requirements-dev.txt         # pinned linter version
├── ansible/
│   ├── site.yml                 # which role runs on which group
│   ├── requirements.yml         # Ansible collections used
│   ├── group_vars/              # environment settings and vault templates
│   └── roles/
│       ├── common/              # baseline packages, services, host names
│       ├── web/                 # nginx base configuration
│       ├── webapp/              # guestbook app: cert, TLS nginx proxy, Gunicorn/Flask
│       ├── haproxy/             # load balancer: TLS termination, re-encryption, health checks
│       ├── postgresql/          # database, access control, TLS
│       ├── tls_cert/            # issues certificates from the lab CA
│       ├── node_exporter/       # host metrics agent on every node
│       ├── prometheus/          # monitoring server, scrape config, alert rules
│       ├── alertmanager/        # routing, notifications and local webhook sink
│       ├── grafana/             # dashboards and Prometheus datasource provisioning
│       └── postgresql_backup/   # scheduled pg_dump backups and the restore test
├── scripts/public-audit.sh      # checks the repo is safe to publish
└── .github/
    ├── workflows/lint.yml       # CI: ansible-lint and secret scanning
    └── dependabot.yml           # weekly updates for actions and the pinned linter
```

## Quick start

**Prerequisites:** a Linux host with KVM and libvirt (developed on Rocky Linux 10),
Vagrant 2.4 with the `vagrant-libvirt` plugin, and `ansible-core` 2.16 or newer
(tested with 2.16 and 2.21).

```bash
git clone https://github.com/kobbyprincee/ansible-vagrant-homelab.git
cd ansible-vagrant-homelab

# 1. Base box (the official Rocky 9 libvirt image) and collections
curl -LO https://dl.rockylinux.org/pub/rocky/9/images/x86_64/Rocky-9-Vagrant-Libvirt.latest.x86_64.vagrant.libvirt.box
vagrant box add --name rocky9-local --provider libvirt ./Rocky-9-Vagrant-Libvirt.latest.x86_64.vagrant.libvirt.box
ansible-galaxy collection install -r ansible/requirements.yml

# 2. Secrets: these are NOT in the repository, you create your own
openssl rand -base64 32 > .vault_pass && chmod 600 .vault_pass
cp ansible/group_vars/all/vault.yml.example ansible/group_vars/all/vault.yml
# edit the file and replace all CHANGE_ME values (CA passphrase, database
# password and Grafana admin password) with random values; vault_alert_webhook_url
# is optional (unset uses the local webhook sink on mon), then encrypt it:
ansible-vault encrypt ansible/group_vars/all/vault.yml

# 3. Build everything (Vagrant runs the Ansible playbook at the end)
vagrant up --provider=libvirt
```

### Verify it works

```bash
# HTTPS, verified against the lab CA: responses alternate between web1 and web2
for i in 1 2 3 4; do curl -s --cacert pki/ca/ca.crt https://192.168.60.10/ | grep -o 'Served by <strong>web[12]</strong>'; done

# Read and write: submit an entry through the load balancer, then read it back
curl -si --cacert pki/ca/ca.crt -X POST -d 'name=Ada' -d 'message=Hello from the LB' https://192.168.60.10/entries | head -5
curl -s --cacert pki/ca/ca.crt https://192.168.60.10/ | grep -F 'Hello from the LB'
# and confirm it is really in PostgreSQL, stamped with the node that wrote it
vagrant ssh db -c "sudo -u postgres psql -d appdb -c 'SELECT id, name, message, written_by FROM guestbook_entries ORDER BY id DESC;'"

# Plain HTTP is redirected
curl -sI http://192.168.60.10 | head -3

# Web nodes serve HTTPS only, and only the load balancer can reach them
vagrant ssh web1 -c "sudo ss -ltnp | grep -E ':80 |:443 '"          # only :443
vagrant ssh lb -c "curl -sS --max-time 3 http://192.168.60.11/ || true"  # fails
vagrant ssh lb -c "curl -sS --cacert /etc/pki/ca-trust/source/anchors/homelab-ca.crt https://web1/healthz"  # ok
vagrant ssh lb -c "openssl s_client -connect 192.168.60.11:443 -servername web1 \
  -CAfile /etc/pki/ca-trust/source/anchors/homelab-ca.crt \
  -verify_hostname web1 -brief </dev/null 2>&1 | grep -E 'Verification|Protocol'"  # Verification: OK
vagrant ssh web1 -c "sudo firewall-cmd --list-all"                       # 443 from lb only
vagrant ssh lb -c "sudo ss -tnp | grep -E '192.168.60.1[12]:443'"      # HAProxy TLS sessions to web1/web2

# The web tier reaches the database over verified TLS
PW=$(ansible-vault view ansible/group_vars/all/vault.yml | awk -F'"' '/vault_postgresql_db_password/{print $2}')
vagrant ssh web1 -c "sudo dnf install -y postgresql >/dev/null 2>&1; \
  PGPASSWORD='$PW' psql 'host=db dbname=appdb user=appuser sslmode=verify-full sslrootcert=/etc/pki/ca-trust/source/anchors/homelab-ca.crt' \
  -c 'select ssl, version from pg_stat_ssl where pid = pg_backend_pid();'"

# Prometheus sees every node: expect lb, web1, web2, db and mon, each with value 1
curl -sG http://192.168.60.14:9090/api/v1/query --data-urlencode 'query=up{job="node"}' \
  | python3 -c 'import sys,json; [print(r["metric"]["host"], r["value"][1]) for r in json.load(sys.stdin)["data"]["result"]]'

# Alertmanager is ready and registered as a Prometheus alertmanager
vagrant ssh mon -c "amtool check-config /etc/alertmanager/alertmanager.yml"
curl -s http://192.168.60.14:9093/-/ready; echo
curl -s http://192.168.60.14:9090/api/v1/alertmanagers | python3 -m json.tool

# Send a synthetic alert and read the notification delivered to the local sink
PW_GRAFANA=$(ansible-vault view ansible/group_vars/all/vault.yml | awk -F'"' '/vault_grafana_admin_password/{print $2}')
vagrant ssh mon -c "amtool --alertmanager.url=http://192.168.60.14:9093 alert add TestAlert severity=warning host=mon --annotation=summary='Synthetic notification test'"
sleep 35
vagrant ssh mon -c "sudo journalctl -u alert-sink -n 15 --no-pager"   # expect TestAlert firing
vagrant ssh mon -c "sudo systemctl restart alertmanager"             # clear the synthetic alert

# Grafana is healthy with the provisioned datasource and dashboards
curl -s http://192.168.60.14:3000/api/health; echo
curl -s -u "admin:$PW_GRAFANA" http://192.168.60.14:3000/api/datasources | python3 -m json.tool
curl -s -u "admin:$PW_GRAFANA" "http://192.168.60.14:3000/api/search?type=dash-db" | python3 -m json.tool

# Take a backup now and prove it restores (a scratch database is created and dropped again)
vagrant ssh db -c "sudo systemctl start pg-backup.service && sudo systemctl start pg-restore-test.service && sudo journalctl -u pg-restore-test -n 12 --no-pager"

# Re-running changes nothing
vagrant provision
```

The monitoring UIs are reachable from the host machine on `mon`:

- Prometheus: `http://192.168.60.14:9090` (Status, Targets shows every node; Alerts shows the rules)
- Alertmanager: `http://192.168.60.14:9093` (active alerts, silences)
- Grafana: `http://192.168.60.14:3000` (log in as `admin` with the vault's `vault_grafana_admin_password`; the **Homelab** folder holds the provisioned dashboards)

## Backup and recovery

The `db` node backs itself up with two systemd timers:

| Job | Schedule | What it does |
|---|---|---|
| `pg-backup` | daily, 02:30 | Dumps `appdb` (custom format) and the cluster roles, verifies the archive, writes a sha256 marker last, keeps the newest 14 sets |
| `pg-restore-test` | weekly, Sunday 03:30 | Restores the newest set into a scratch database, checks the checksums, a canary token written just before the dump, and the table list, then drops the scratch database |

Both timers use `Persistent=true`, so a run missed while the VM was off happens at the
next boot. Each job publishes metrics through node_exporter, and Prometheus alerts when a
backup fails, when no backup has succeeded for 26 hours, when a restore test fails, or
when none has passed for 8 days.

```bash
vagrant ssh db
sudo systemctl start pg-backup.service        # take a backup now
sudo systemctl start pg-restore-test.service  # test the newest backup now
systemctl list-timers 'pg-*'
sudo journalctl -u pg-backup -u pg-restore-test -n 30 --no-pager
```

Restoring for real (into a rebuilt database; objects are dropped and recreated):

```bash
sudo -u postgres pg_restore --clean --if-exists --no-owner --exit-on-error \
  --dbname=appdb /var/backups/postgresql/appdb-<timestamp>.dump
```

The disaster drill that was rehearsed: copy the newest set to the laptop, destroy the
`db` VM, rebuild it with Ansible (which recreates an empty database), restore from the
laptop copy, and confirm the data is back. Limits worth knowing: the backups live on the
VM they protect until copied off, and `pg_dump` gives snapshots, not point-in-time
recovery. See `ansible/roles/postgresql_backup/README.md`.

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
| Prometheus scraped only one node; the others were missing from its config | Provisioning ran while the other VMs were powered off, so Vagrant left them out of the generated inventory. Start every VM (`vagrant up`), then re-run `vagrant provision` |
| `postgresql_table` failed with `Unsupported parameters: db` | Current `community.postgresql` names the parameter `login_db`. The linter accepted the old name; running the task against a real database caught it |
| A finished backup job looked "not active" to the systemd-state alert | A oneshot unit is inactive between runs by design. Backup health is published as metrics through node_exporter's textfile collector instead, with alerts on failure and on staleness |
| nginx returned `502 Bad Gateway` while Gunicorn was running and listening on `127.0.0.1:8000` | SELinux's stock policy blocks nginx from making outbound network connections. The `webapp` role enables the persistent `httpd_can_network_connect` boolean (and installs `python3-libsemanage` so Ansible can manage it) |

## Roadmap

- Role tests with Molecule
- Copy backups off the host, encrypted
- Point-in-time recovery with WAL archiving (for example pgBackRest)
- HAProxy and PostgreSQL exporters

## About

Built by William Kwabena Akoto as hands-on practice with DevOps tooling on RHEL-family Linux.
Contact: [LinkedIn](https://www.linkedin.com/in/william-kwabena-akoto-07ab68218/) · [Email](mailto:akotowilliam92@gmail.com)

Released under the [MIT License](LICENSE).
