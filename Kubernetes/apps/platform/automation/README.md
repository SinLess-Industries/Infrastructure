# Platform automation

- [n8n](n8n/): workflow automation in the `automation` namespace. The public hostname is unchanged.
- Before reconciliation, supply the SOPS-managed `sinless-games-workload-secrets` Secret in `automation` with `n8n_encryption_key` and `n8n_basic_auth_password`. Do not commit plaintext values.
- The PVC is namespaced. A namespace change does not migrate any existing data.

## Flux layout

The namespace root registers suspended, per-component Flux Kustomizations. Deployable manifests are under each release directory. DNS definitions stay app-owned and reconcile separately.

n8n’s DNS files stay separate from the app release and are reconciled only by ExternalDNS.
