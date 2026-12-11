# Prometheus Proxmox guests

This environment manages the existing primary (VM 257 on PVE-01,
10.42.0.251) and replica (VM 254 on PVE-04, 10.42.0.252) via the shared
Proxmox VM module. State is isolated in R2 at
`terraform-state/prometheus/terraform.tfstate`. Both guests are already in state.
The original LXC 105 and exporter LXC 104 are retired.

Pass the Git-ignored `-var-file=candidate.tfvars` when planning against
production. It enables `adopt_existing_vms` and supplies the existing
`primary_candidate` settings, including the staged Debian image, MAC, SSH
public key, and static address. Do not plan or apply against production with
the primary unset. The module address and VM name retain the original
candidate naming so Terraform can keep managing the same VM. VM 257 uses
`cpu_type = "host"` because the earlier CPU profile required AES instructions
not exposed by PVE-01. Both guests start at host boot.

Use SOPS-encrypted credentials for R2 and Proxmox, and review the live plan.
Neither Terraform state nor credentials belong in Git. Use the
[Ansible collector guide](../../../ansible/playbooks/prometheus.md) for service
configuration and the [HA runbook](../../../monitoring/prometheus-ha/README.md)
for backups and failover.
