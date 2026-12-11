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

## Vault SecretStore

The namespaced `vault` store uses the `vault-reader` service account and short-lived
Kubernetes tokens. Vault can verify that identity via TokenReview. Its Vault policy
can read only `kv/data/eso/external-secrets/*` and does not permit writes or listing.
Use full remote paths such as `eso/external-secrets/example` in ExternalSecret
references. No Vault credential is saved in Kubernetes for this authentication.

The HTTPS address is a specific Vault voter, not an HA client endpoint. A live
standby can forward requests to the leader, but an outage of that address can
interrupt refreshes. Do not move existing application secrets until a redundant
endpoint and a namespace-specific access design have been tested.

Vault uses independent Raft storage; the separate Consul secrets engine issues
15-minute catalog-read tokens. Do not use its issuer or a Vault root token in apps.
