# Proxmox roles and maintenance

The default `task ansible:audit-proxmox` only reads the live cluster.
`task ansible:configure-proxmox` also defaults to the audit. No role creates
or joins clusters, rewrites physical networking, provisions disks, or
reboots hosts as a side effect.

| Phase | Role | Purpose |
| --- | --- | --- |
| time | Proxmox Time Synchronization | UTC, Chrony, explicit stratum-1 sources |
| access | Proxmox Access | Cluster users, groups, roles, and ACLs |
| root-shell | Proxmox Root Shell | Reuse workstation configuration with server-safe choices |
| certificates | Proxmox Certificates | Private management names, Cloudflare DNS-01 and Proxmox ACME |
| proxmenux | Proxmox ProxMenux | Reviewed CLI-only helper |
| exporter | Proxmox Exporter | Per-node scrape endpoints for production Prometheus |
| firewall | Proxmox Firewall | Reviewable management-network policy, not blind activation |
| audit-logging | Proxmox Audit Logging | Targeted local audit and optionally approved off-host logging |
| config-backup | Proxmox Configuration Backup | Configuration encrypted on the node, fetched to the controller |
| separate update playbook | Proxmox Guarded Updates | Reviewed APT plan, one node at a time, no reboots |

Preview one phase:

```sh
task ansible:configure-proxmox -- --check --limit pve-03 -e '{"proxmox_phases":["time"]}'
```

A real apply requires `proxmox_maintenance_apply: true`, an exact phase list,
the approved SSH identity, and the configuration-backup public age recipient.
Before an apply, the play checks the cluster view from all three nodes, even
if only one node is selected. It stops on disagreement or lost quorum. The batch order
does not authorize a reboot, firewall activation, a new credential, or an
ACME order; follow each role's separate verification and opt-in requirements.
No credentials belong in inline task arguments; load private values from
an approved secret source, not from Git.

Guarded package updates use `task ansible:update-proxmox -- --limit pve-03`
for the first preview. Apply only after reading the update role's requirements.

To add one fresh node, use the separate join playbook. See
[Proxmox | Join Node](roles/proxmox-node-join/README.md) for inventory, preview,
and approval requirements.
