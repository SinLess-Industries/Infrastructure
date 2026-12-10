# Local workflows

Run commands from the repository root unless noted. The controller uses Go Task, uv and the Python version in `.python-version`. SOPS, age/GPG, jq and OpenSSH are needed for the corresponding security tasks. Direnv is optional.

| Task or command | Current status |
| --- | --- |
| `task --list-all` | Lists tasks from `.taskfiles/`, including placeholders and old wrappers. |
| `task python:setup`, `task ansible:setup` | Set up the root virtualenv and install the pinned Python dependencies. |
| `task setup` | Enables the tracked Git hook in this clone. Review it first: it can encrypt working-tree files. |
| `task ansible:galaxy` | Installs the pinned collections into `.local/ansible/`. Upstream tags verified; latest install attempt hit a Galaxy cache error. |
| Inventory command in [Ansible](../../ansible/README.md#inventory) | Parses selected sources locally. It makes no SSH connections. |
| `task python:check` | Checks tracked SOPS files without keys; it does not inspect untracked files. |
| `task check:sops` | Attempts decryption without printing values; requires local keys and valid ciphertext. It can fail if a plaintext `.sops.yaml` is present. |
| `task encrypt`, `task decrypt` | Modify matching YAML in place. Prefer `sops edit` for individual files. See [secrets](../security/secrets.md). |
| `task ssh:ca:init`, `task ssh:cert:issue`, `task ssh:keys:generate`, `task ssh:keys:sign` | Local key generation and signing, not deployment. Use the root virtualenv for bulk key tasks. |
| `task legacy:setup`, `task legacy:check` | Restore an ignored, pinned checkout on demand, then verify it and render its example manifests locally. Do not run its deployment scripts. |
| `task check:ansible` and live Ansible wrappers | Blocked until playbooks and roles are restored. |
| `task check:kubernetes` | Blocked until the overlay and pilot paths it references are rebuilt. |
| `task check:terraform` | Formatting only; it can pass on a Terraform skeleton. |
| `task terraform:test`, `task homelab:inventory:test`, `task homelab:plan`, `task terraform:r2:init`, `task grafana:plan` | Blocked by missing modules, environment roots, or their inputs. |
| `task check` | Not a readiness check while the Ansible and Kubernetes inputs are missing. |

Helper scripts in `ansible/files/bin_commands/` are source assets, not commands wired to any role. Review them before use. The existing CI workflow checks SOPS ciphertext; it does not build or deploy the homelab.
