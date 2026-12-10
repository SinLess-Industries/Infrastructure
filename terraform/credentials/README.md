# Terraform credentials

- `r2-backend.sops.yaml`: R2 object credentials for the Terraform backend.
- `k8s-prod-proxmox.sops.yaml`: API token scoped to the production Talos deployment.
- `proxmox-cluster-ca.pem`: public cluster CA used to verify the API connection.

The YAML files are encrypted with age and GPG. Never add the corresponding private keys or decrypted copies to Git. Go Task injects credential values into the process environment without writing a plaintext file. Use `sops edit` for credential updates. Run `task setup` in each clone to activate the pre-commit guard. Do not publish these files to the legacy public repository.
