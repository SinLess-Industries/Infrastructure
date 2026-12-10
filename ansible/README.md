# Ansible rebuild

This tree contains inventories, group variables and Jinja templates. There are no runnable playbooks or roles here yet. The variables describe intended defaults; their safety flags are not enforcement until a role implements and tests them.

## Controller setup

Run `task python:setup` from the repo root for the shared `.venv`. Python dependencies stay in `ansible/requirements.txt`. Galaxy dependencies in `requirements.yaml` are pinned: `ansible.posix` for authorized keys, `community.docker` for Docker and Compose, and `community.proxmox` for scoped API tasks. Host setup and cluster membership will use repo-owned roles. Proxmox API tasks also need `proxmoxer` and `requests` on the execution host. The release tags were checked; the Galaxy install test hit a cache error, so verify installation before wiring roles.

See the [configuration reference](../docs/ansible/configuration.md) for a file-by-file guide to the variables.

## Inventory

From the repo root, inspect the layout without connecting to hosts:

```sh
ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg" .venv/bin/ansible-inventory \
  -i ansible/inventory/all.yaml \
  -i ansible/inventory/homelab/proxmox.yml \
  -i ansible/inventory/homelab/kubernetes-production.yaml --graph
```

`inventory/all.yaml` defines groups but loads no sibling files. Select sources explicitly. The merge above lists the three Proxmox members, no change targets, and no Talos SSH hosts. Review the dev and DNS inventories separately before including them. The prospective Talos node addresses are recorded as plan data, not SSH hosts.

When wiring a playbook, explicitly verify which variable files it loads. Ansible searches next to its inventory or playbook sources; `group_vars/all/` here is not automatically loaded by playbooks in `ansible/playbooks/` with inventory in `ansible/inventory/homelab/`. The nested Kubernetes production files also do not automatically match `kubernetes_prod`. Use explicit `vars_files` or move vars beside the inventory that owns them, then verify with a local fixture.

## Configuration

| Area | Intended defaults |
| --- | --- |
| Accounts and groups | Three unprivileged homelab groups; no automatic account enrollment, memberships or passwordless sudo. Use encrypted account definitions and password hashes in `ansible/config/users.sops.yaml`. |
| Packages and time | Nano, not Vim. Ubuntu security profile lists AppArmor, unattended upgrades and CrowdSec detection. The firewall bouncer, auditd, Wazuh agent and separate runtimes are opt-in. Chrony uses four stratum 1 upstreams; generic NTP references the same list. Chrony is client-only by default. |
| SSH and shell | Strict host verification and separate public CAs. SSH changes are opt-in. The SinLess Industries banner is retained. Zsh setup is for `sinless777` only, with Nano and optional Starship. |
| Proxmox | Inspection first. No automatic joins, disk changes, networking reloads, certificates, ACLs or token creation. A future join role must skip confirmed members and stop on inconsistent membership or loss of quorum. |
| Wazuh | Standalone PVE-03 pilot remains unchanged. Proposed defaults keep enrollment, active response and external integrations off. |

See [template review and rollout gates](../docs/ansible/template-status.md). Test rebuilt roles with disposable hosts before running a playbook against the homelab.
