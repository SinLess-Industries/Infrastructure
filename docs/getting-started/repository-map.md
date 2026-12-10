# Repository map

| Path | Contents and status |
| --- | --- |
| [README](../../README.md), [.envrc](../../.envrc), [.python-version](../../.python-version), [.editorconfig](../../.editorconfig) | Entry point, credential-free local shell setup, Python pin, and editor settings. |
| [Taskfile](../../Taskfile.yaml), [.taskfiles](../../.taskfiles) | Modular task definitions for Ansible, Proxmox, Terraform, Kubernetes, Grafana, legacy references, SOPS, SSH, and Python. See [workflows](workflows.md) for missing inputs. |
| [Ansible](../../ansible/README.md) | Inventory sources, group variables, templates, and helper assets. Playbooks and roles are placeholders. |
| [Config](../../config), [.sops.yaml](../../.sops.yaml) | SSH and account configuration plus the SOPS policy. The filename alone does not guarantee ciphertext. |
| [Kubernetes](../../kubernetes/README.md) | App catalog and rollout decisions. Deployable overlays and the old mesh pilot are absent. |
| [Terraform](../../terraform/modules/README.md) | Reusable module layout only. Environment roots and module implementations are absent. |
| [Scripts](../../scripts), [hook](../../.githooks/pre-commit), [CI](../../.github/workflows/sops-secrets.yaml) | Tooling and secret checks. No automatic deployment is configured here. |
| [Docs](../README.md) | Current checkout documentation and validation notes. |

Local-only `.venv/` and `.local/` are not portable repo contents. Do not assume they exist in another clone, and never commit them. Use the legacy reference tasks only when you intentionally need the pinned older repository. It is not the source of truth for this rebuild.
