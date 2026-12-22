# Debian 13 Kubernetes VM provisioning

Ansible owns the configuration in `group_vars/kubernetes/proxmox-stack.yaml` and
`defaults/20-versions-and-network.yaml`. Proxmox Terraform consumes a generated, non-secret
JSON variable file, and uses template 9011 on PVE01, 9013 on PVE03, or 9014 on PVE04.
The separate R2 key is `terraform-state/kubernetes/proxmox/terraform.tfstate`.

From `Ansible/`, validate the shared values without cloud credentials or a live deployment:

```sh
.venv/bin/ansible-playbook -i localhost, playbooks/plan-kubernetes-proxmox.yaml
.venv/bin/ansible-playbook -i localhost, playbooks/plan-kubernetes-proxmox.yaml -e @examples/kubernetes-proxmox-planning.yaml
```

A real plan requires a chosen node layout, registered IP addresses, public keys, a dedicated
Proxmox API token in SOPS, and an unexpired scoped R2 backend credential. Set
`kubernetes_proxmox_phase=plan` only after those inputs are reviewed. The example
cannot be used in a live plan. This playbook does not apply a plan or bootstrap RKE2.
Before an apply, verify VM ID/address availability, per-node capacity and DNS, and review
the saved plan. The root stack uses protected, stopped clones by default.

For a provisioned Debian 13 guest, enroll its SSH host key using your normal trust process
first. Place only those VMs in a verified inventory group named `kubernetes_provisioned_debian13`
and run `configure-kubernetes-guest-shell.yaml` to reuse the shared Zsh, prompt, and aliases.
The guest play does not install workstation applications, local helper scripts, or desktop profile settings.
Do not run the retired production deployment playbook.

### Provider audit permission and existing stopped VMs

The pinned Proxmox provider also reads an API endpoint requiring `Sys.Audit` at `/`. The narrow role `SinLessKubeTfRootAudit` grants only that permission at the exact root ACL, without propagation, to both the service user and its privilege-separated token. VM, template, and storage write privileges are unchanged.

An earlier apply created all five stopped VM objects but recorded them as tainted after the read error. Do not reapply the saved plan or clear taint until each actual guest configuration (including power state, disks, network, Cloud-Init, and boot flags) has been compared to the reviewed input. A refresh-only plan reads resources without granting permission to start, recreate, or destroy them.
