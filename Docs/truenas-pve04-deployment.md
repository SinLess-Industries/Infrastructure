# TrueNAS on PVE04

One Ansible playbook: `Ansible/playbooks/deploy-truenas-pve04.yaml`. Terraform provisions VM ID **9304** (`truenas-pve04`) on PVE04, with 4 cores, 16 GiB RAM, and a separate 64 GiB boot volume on `local-lvm`. VM is protected with automatic startup disabled. Ansible handles raw-disk mapping locally on PVE04, because Proxmox restricts arbitrary device paths to host root. Terraform ignores only those four SCSI slots.

| Target | Drive size | Observed device |
| --- | ---: | --- |
| scsi1 | ~1 TB | /dev/sdd |
| scsi2 | ~1 TB | /dev/sde |
| scsi3 | ~2 TB | /dev/sdf |
| scsi4 | ~750 GB | /dev/sdg |

The inventory uses unique persistent WWN paths instead of those transient names. The read-only live audit confirmed all four were unused when checked: no partition children, recognizable signatures, mapped users, or Proxmox config references. The apply reruns the tests. Cal's /dev/sdb and the Proxmox boot/LVM disk /dev/sda are never approved targets. An inactive old storage label is not an extra disk.

These are PERC 6/i **logical RAID volumes**, not pass-through physical drives. The controller is shared by Proxmox and Project Cal; do not pass the controller through or change its firmware/mode. Drive health and flush semantics are not equivalent to a dedicated non-RAID HBA. Use this arrangement as a lab or transitional setup rather than counting on it as the only copy of important data. See the [TrueNAS hardware and virtualization guidance](https://www.truenas.com/docs/scale/gettingstarted/tnhardwareguide/).

## One entry point, explicit phases

From `Ansible/`:

```sh
ansible-playbook -i inventory/proxmox.yaml playbooks/deploy-truenas-pve04.yaml
ansible-playbook -i inventory/proxmox.yaml playbooks/deploy-truenas-pve04.yaml -e truenas_phase=audit
ansible-playbook -i inventory/proxmox.yaml playbooks/deploy-truenas-pve04.yaml -e truenas_phase=prepare
ansible-playbook -i inventory/proxmox.yaml playbooks/deploy-truenas-pve04.yaml -e truenas_phase=plan
```

- Default `inventory`: prints intended selection and makes no changes or host connection.
- `audit`: read-only PVE04 checks. Requires trusted PVE04 admin access.
- `prepare`: stage only the 27.0.1 installer, verified against the [publisher checksum](https://download.truenas.com/TrueNAS-27/27.0.1/). It creates or boots no VM. If the publisher is unavailable from PVE04, transfer the ISO using an authorized method and let the playbook hash it on PVE04. Do not bypass TLS or checksum verification.
- `plan`: require the verified ISO, revalidate the four volumes and unused ID, and save a private Terraform plan. The dedicated state key is `terraform-state/truenas/pve04/terraform.tfstate`, not the Kubernetes stack.
- `apply`: pass `truenas_apply_approved=true`, `truenas_perc_logical_volumes_accepted=true`, the reported `truenas_approved_plan_dir` and `truenas_approved_plan_sha256`. Only the exact create-only plan is accepted. Ansible reaudits before attaching by WWN, without backups or replication on the raw mappings, and verifies the VM is still stopped. If attachment fails, don't rerun create against the existing VM; inspect the private apply log and the exact VM config.

The live Terraform plan/apply needs a **separate** privilege-separated `truenas-pve04@pve!…` API token in encrypted `Terraform/stacks/pve04-truenas/credentials.sops.yaml` with string fields `TF_VAR_proxmox_api_token_id` and `TF_VAR_proxmox_api_token_secret`. The dedicated privilege-separated token was issued and stored encrypted; do not substitute a shared provider token. Grant only VM ID 9304, read-only ISO access and PVE04 inspection, allocation on `local-lvm`, and bridge use as actually required. Never give Terraform a root token to bypass device path checks. Use trusted host-root SSH or an administrator-authorized local Ansible session on PVE04 for the audit and raw attach stages.

Booting the TrueNAS installer and creating/importing a pool are separate decisions. Install onto the **64 GiB virtual boot disk** only. Never choose any of the four data volumes in the installer.

## Verified deployment

On 2026-12-20 Terraform created VM 9304, and Ansible attached the four approved PERC volumes on SCSI 1–4. The installer ISO and separate 64 GiB boot disk are attached. The protected VM is stopped; TrueNAS and its storage pool are not configured yet. Project Cal and the Proxmox system volume were excluded.
