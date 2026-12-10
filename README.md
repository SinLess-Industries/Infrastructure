# SinLess Industries Infrastructure

This checkout is being rebuilt. Inventory, policy variables, and templates are being reviewed before roles and deployment roots are restored. The running homelab is not managed by this checkout yet.

| Path | Responsibility |
| --- | --- |
| [Ansible](ansible/README.md) | Inventory and configuration for existing Linux and Proxmox hosts. Roles and playbooks are not in this rebuild yet. |
| [Terraform modules](terraform/modules/README.md) | Planned owner of Proxmox guests and Talos bootstrap. Reusable modules and environment roots are not in this checkout yet. |
| [Kubernetes](kubernetes/README.md) | Talos topology and Flux application planning. The catalog is not a deployment manifest. |
| [Template review](docs/ansible/template-status.md) | What can be tested locally and what must not be used yet. |

See the [documentation index](docs/README.md) for the repository map, configuration reference, and command status.

## Local setup

1. Run `task --list-all` to see commands. The root file loads modules from `.taskfiles/`; a listed command may still reference files removed during the rebuild.
2. Run `task python:setup` to create the root `.venv/` with the version in `.python-version`.
3. Review `.envrc`, then run `direnv allow` if you use direnv. It sets local paths only; it does not load `.env`, credentials, or a kubeconfig.
4. Run `task setup` in each clone to enable the tracked pre-commit hook. Git does not enable hooks on clone.

Use the targeted checks in the Ansible guide. The umbrella `task check`, deployment tasks, and environment plans are not readiness checks until their missing playbooks, overlays and environment roots are rebuilt.

## Secrets and SSH

Keep credentials, private keys, Terraform state and raw backups outside Git. Edit encrypted YAML with `sops edit` and use command-scoped credential loading. Verify ciphertext before staging; a `.sops.yaml` suffix does not encrypt a file. Avoid bulk decrypt during normal work. If you decrypt in place, re-encrypt and verify the staged version before committing. Do not commit editor backup files.

The SSH tasks use separate user and host CAs. Keep signing keys in ignored `.local/pki/ssh/`, back them up encrypted offline, and share only the corresponding public keys. Review [template blockers](docs/ansible/template-status.md) before changing trust on any host. The scripts do not install trust or change live logins.

To issue a certificate for an existing public key, use `task ssh:cert:issue` with `TYPE`, `PUBKEY`, `KEY_ID` and `PRINCIPALS`. To manage keys in bulk, verify `config/ssh.sops.yaml` is encrypted before editing it, then use `task ssh:keys:generate` and `task ssh:keys:sign`. These commands only manage local key material. Test new trust separately before removing existing login paths.

The disposable R2 lock test passed previously. That does not initialize the rebuilt Terraform backend or make a state-key prefix an access boundary. Review who can read the bucket before storing Talos machine secrets there.

## Public checkout

This repository contains the infrastructure code and configuration examples.
Live credentials, encrypted credential bundles, recovery keys, Terraform state,
and admin kubeconfigs are not distributed here. Supply your own local
credentials for Terraform and SOPS before using deployment tasks. Check the
environment-specific README before planning an apply.
