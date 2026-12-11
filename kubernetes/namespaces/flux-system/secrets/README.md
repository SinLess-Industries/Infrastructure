# Cluster-shared secrets

The Cloudflare domain variables are SOPS-encrypted here and applied by
`scripts/k8s-prod-domain-variables.sh`. This directory is never published
in the Flux artifact. The GHCR pull Secret, `ghcr-pull`, is provisioned
out-of-band by `scripts/k8s-prod-flux-ghcr-auth.sh`. Do not put plaintext
tokens or operator recovery credentials in this folder.

## Flux-managed SOPS Secrets

`managed/` is the only exception to bundle exclusion. The publish guard
allows SOPS-encrypted Kubernetes Secrets in that directory after validating
ciphertext. Add a `*.sops.yaml` resource with encrypted `data` to that
directory's Kustomize index. Flux decrypts it using the dedicated age
identity in the `flux-system/sops-age` Secret. The private key is provisioned
out-of-band, never committed. The public recipient is available in the
`flux-sops-recipient` ConfigMap. Keep an offline backup of the private key
or re-encrypt managed files for a replacement identity before restoring.
All existing bootstrap and workload credentials remain separately managed.
