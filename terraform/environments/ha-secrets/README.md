# HA secrets VM inventory and Terraform adoption

This environment uses the [shared Proxmox VM module](../../modules/proxmox-vm/README.md)
to describe the three **existing** Debian guests that host Vault and Consul.
Neither service is configured by this Terraform, and no secret values are inputs.

| Guest | Proxmox node | VM ID |
| --- | --- | ---: |
| ha-secrets-01 | pve-01 | 251 |
| ha-secrets-02 | pve-03 | 252 |
| ha-secrets-03 | pve-04 | 253 |

Each has two host CPU cores, 4 GiB RAM, one 24 GiB local-lvm disk, and an
existing boot seed ISO on the host. The seed ISO IDs reference the existing
files; this environment does not read, copy, or regenerate them. Guest IPs
and Vault and Consul settings remain managed outside this Terraform.

## Review before taking ownership

1. Confirm none of these VM IDs is already tracked in another Terraform state.
   Use the dedicated R2 state key `terraform-state/ha-secrets/terraform.tfstate`
   with lockfiles enabled and do not migrate other state into it.
2. Use SOPS-backed R2 credentials and the local, Git-ignored
   `terraform/credentials/proxmox-audit.sops.yaml` Proxmox API token. For a
   plan-only check, give the token read access to these VMs and the required
   host/storage metadata. Keep TLS verification enabled.
3. Run `terraform init` and then `terraform plan -var=adopt_existing_vms=true`
   in this directory. The opt-in stays enabled for this environment after
   adoption. Do not reuse the environment to provision fresh guests.
4. Review the result before any apply. The expected VM actions are three
   imports with no creates, deletes, replacements, or updates. The local
   `terraform_data.adoption_guard` may be created; it has no effect on Proxmox.
   Stop if any VM update or replacement is proposed, even if it looks minor.
5. Apply only an explicitly reviewed import-only VM plan, and verify a
   follow-up plan is a no-op and Vault and Consul still each have three voters.

## Adoption status

The three existing VMs were imported into the dedicated R2 state on 2026-12-11.
The apply made no VM changes. All three VMs remained running, and a subsequent
live plan reported no changes. Keep passing `-var=adopt_existing_vms=true` when
planning this environment.
