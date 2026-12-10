# Secrets and access

The [.sops.yaml policy](../../.sops.yaml) and local age/GPG keys protect sensitive YAML. Keep private keys in owner-only storage and keep an encrypted recovery copy off the desktop. Do not publish recovery material, API credentials, kubeconfigs, state, plans, editor backups, or rendered files with secrets.

| Path | Handling |
| --- | --- |
| `ansible/config/users.sops.yaml` | Encrypted account source referenced by the Ansible guide. Use password hashes, not plaintext passwords. |
| `config/users.sops.yaml` | Separate local file observed in plaintext. Do not stage unless it is encrypted and you have decided which account file is canonical. |
| `config/ssh.sops.yaml` | Encrypted input to SSH key generation and signing. Change it with `sops edit` after verifying ciphertext. |
| `.local/pki/ssh/` | Private user/host signing keys and generated identity files. Never commit them. Only share the public CA keys with their matching trust consumers. |

Use `sops filestatus PATH` to check encryption without printing contents. Prefer `sops edit` to in-place decryption. The [pre-commit hook](../../.githooks/pre-commit) checks staged SOPS data, and the [GitHub workflow](../../.github/workflows/sops-secrets.yaml) checks tracked ciphertext without private keys. Configure branch protection separately if a private remote is published. Neither control reverses a leak after a push.

The repository `.envrc` loads paths only. Use command-scoped secret injection; don't source legacy credential export templates. For an exposed credential, revoke or rotate before considering history cleanup.
