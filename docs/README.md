# Infrastructure documentation

These pages describe the current rebuild, not what is installed in the homelab. Start with [the repo map](getting-started/repository-map.md) and [local workflows](getting-started/workflows.md).

| Area | Guide |
| --- | --- |
| Ansible inventories, policies, roles and templates | [Ansible](../ansible/README.md), [configuration reference](ansible/configuration.md), [template review](ansible/template-status.md) |
| Proxmox members and safety boundaries | [Homelab inventory](homelab/inventory.md) |
| Talos topology, Flux, planned apps | [Kubernetes](../kubernetes/README.md), [catalog guide](kubernetes/app-catalog.md) |
| Terraform, Grafana, and R2 | [Terraform](terraform/README.md) |
| SOPS, account files, SSH signing, and Git checks | [Secrets and access](security/secrets.md) |
| Dependencies, tasks, CI, and missing inputs | [Local workflows](getting-started/workflows.md) |

A command listed by Go Task is not proof the referenced playbook, overlay, or Terraform root exists.
