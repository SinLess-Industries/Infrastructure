# Terraform and Grafana

[Terraform modules](../../terraform/modules/README.md) currently documents the directory convention; the guest, Talos and Grafana implementations are not present. The scripts and Taskfile entries for them are retained as scaffolding. Do not initialize a backend, import, or apply based on those wrappers alone.

When restoring the code:

1. Put providers, a provider lockfile and backend settings in each environment root. Keep reusable modules independent of backend credentials.
2. Keep state in private R2 storage with separate object keys per environment. Use locking and verify contention against a disposable object. A prior disposable test passed; this checkout is not initialized.
3. Treat state and saved plans as sensitive, especially for Talos machine secrets. A separate state key does not limit who can read it. Review bucket access before writing real state.
4. Preview a single disposable Talos VM before creating a cluster. No changes to existing guests should appear on that plan.
5. Restore Grafana as a separate root; verify state ownership and compare a live plan before importing or changing dashboards and alerts.

Supply backend credentials only to the relevant command using SOPS. Do not place values in the backend configuration, tracked variables, or logs.

## Reusable Proxmox VMs

Use the [Proxmox VM module](../../terraform/modules/proxmox-vm/README.md) for new ISO or cloud-image guests. Existing Talos and LAN DNS resources still use their original addresses.

The [HA secrets environment](../../terraform/environments/ha-secrets/README.md) uses the module to describe the three existing Vault and Consul VMs.
