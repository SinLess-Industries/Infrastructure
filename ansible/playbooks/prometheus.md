# Prometheus collectors
Run commands from `ansible/` with `-i inventory/homelab/prometheus.yaml`
and `playbooks/prometheus.yaml`. Keep SSH host key checking enabled.
The inventory records VM 257's static address. Changes check the guest
hardware UUID. For VM 254, supply a verified administrator SSH identity.
Refresh its encrypted configuration from the live replica before activating
it: the pre-cutover snapshot does not include the current exporter addresses.

- **Audit** is the default and reads systemd status. It does not write guest files.
- **Stage**: add `--limit <exact-hostname> -e prometheus_action=stage`.
  Place each host's complete config at
  `.local/prometheus/<inventory-hostname>/prometheus.sops.yaml` in the repo root. This path is Git-ignored. Ansible
  decrypts the input locally, renders the full config with Jinja, and keeps
  remote write off unless explicitly enabled. Never commit tokens.
  The role checks the full configuration with the host's `promtool`.
  It does not start or restart the service. Version any new referenced
  assets under `/etc/prometheus/releases/` and use absolute paths.
- **Activate**: add `--limit <exact-hostname> -e prometheus_action=activate`.
  The role backs up the config it replaces and checks `/-/ready` after start.
  Activation of VM 254 additionally requires
  `-e prometheus_confirm_replica_restart=true`. For rollback, restore the
  backed-up config (and prior systemd override, if changed), then restart
  just that collector and verify readiness.

VM 257 is the production primary at 10.42.0.251. The full Jinja-rendered
configuration uses the existing pve01 HA identity. Both helper services
run locally. The activation command for the primary includes
`-e prometheus_remote_write_enabled=true -e prometheus_confirm_remote_write=true`.
Keep VM 254 running as the replica and never start an additional writer
with the same primary identity.

## Native Proxmox exporters

PVE-01 now serves the API metrics on its restricted LAN port 9221 and hardware
capacity on 9222. The API service binds to loopback and a separate LAN
listener only accepts the approved collector addresses and Proxmox targets.
It uses trusted Proxmox DNS names and does not disable TLS verification.
The backup API exporter remains on VM 254, behind the mTLS failover helper.
VM 257 uses static LAN address 10.42.0.251.

Exporter container 104 was removed after the old primary, VM 257, and VM 254
were verified against the new paths. The existing PBS backup was retained.
The original primary collector was LXC 105. Its existing PBS backup was retained
for recovery; if restoring, do not start its writer while VM 257 is active.
