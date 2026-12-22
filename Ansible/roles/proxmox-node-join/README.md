# Proxmox | Join Node

Use only on a freshly installed standalone host. Proxmox overwrites its
existing /etc/pve management configuration when it joins. The playbook
does not migrate guests, provision disks, change networking, add SSH keys,
or update the repository inventory on success. A failed join is not retried
automatically; inspect both candidate and cluster before recovery.

Copy the example inventory to a local file. Enter one candidate name and an
unused 10.42.0.0/24 management IP, verify the candidate SSH host key out of
band, and use a strict known hosts file plus an authorized controller SSH
identity. The candidate name must match the installed hostname and its Proxmox
version must match pve-03. The candidate should have working time sync.

Preview only:

```sh
task ansible:join-proxmox-node -- -i /path/to/candidate.yaml --check
```

Before an actual join, stage an authorized SOPS-encrypted JSON or YAML
document on the controller with just the cluster root password field
`root_password`, have SOPS available, and ensure the candidate has Python
pexpect installed. Never pass the password on the command line. The existing
anchor needs age and the controller must have the matching external recovery
identity for the encrypted config backup. Supply these non-secret control
values in controller extra-vars after review:

- `proxmox_join_apply: true`
- `proxmox_join_confirm_node`: exact candidate inventory name
- `proxmox_join_accept_replace_config: true`
- `proxmox_join_sops_file`: absolute path outside the repository
- `proxmox_config_backup_recipient`: age public recipient

Nothing can join while the three known nodes disagree about membership.
Initial credentials are read only during approved apply, not during preview.
The role uses the native API path with the known anchor fingerprint and never
passes `--force` or `--use_ssh`. An installation outside this management
network or using additional Corosync links needs a separately reviewed plan.
