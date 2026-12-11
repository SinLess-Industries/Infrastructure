# External Secrets Operator

Flux manages a least-privilege, namespace-scoped pilot in `external-secrets`.
There is no SecretStore or ExternalSecret configured by default, and no existing
workload credentials are migrated. Before authorizing another namespace, review
its namespace RBAC and the provider policy.

Cloudflare Secrets Store is write-only through its management API: the API
returns metadata, not secret values. Use native bindings for Cloudflare
Workers; there is no direct Cloudflare Secrets Store pull path for ESO.
Keep secrets needed by Kubernetes in a separately authorized runtime backend
such as the standalone OpenBao VM, or in SOPS until that is configured.

The pinned upstream chart declares compatibility with Kubernetes >=1.19,
but the upstream support matrix only tests the current ESO minor against
Kubernetes 1.37. This pilot is smoke-tested on the current 1.35 cluster; do
not expand rollout solely on the basis of the chart version constraint.
