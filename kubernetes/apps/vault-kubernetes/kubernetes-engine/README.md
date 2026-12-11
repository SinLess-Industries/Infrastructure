# Vault Kubernetes credentials

Vault's `kubernetes/` secrets engine issues short-lived API tokens. This
is separate from ESO reading KV secrets via the `talos-eso` auth mount.

- `kubernetes/creds/pod-status-read` issues a token for the existing
  `pod-status-reader` service account, in `vault-kubernetes` only. The default
  token TTL is 10 minutes and the maximum is 15 minutes. It can get and list
  pods, but not pod logs or secrets, and not resources in other namespaces.
- `kubernetes-pod-status-credentials` is a Vault policy that only allows issuing
  that role. Bind it to an approved caller identity, not an ESO or root token.
- The issuer refresh CronJob, every 10 minutes, requests a one-hour Kubernetes
  token for `vault-token-minter`. Its own job token is never stored in Vault.
  The minter can request a token only for `pod-status-reader`. No persistent
  Kubernetes ServiceAccount token Secret is used.
- The refresh job targets the active member among the three TLS-verified Vault
  peers. Vault's `kubernetes-engine-issuer` policy only permits updating
  `kubernetes/config`; it cannot read KV secrets or issue consumer credentials.

## Operations

Monitor `vault-kubernetes-issuer` jobs for failures and alert if no successful
run has occurred in 30 minutes. An outage past token expiry should stop new
issuance rather than fall back to a permanent token. After recovery, run the
CronJob once and verify a credential works from the Kubernetes API. Existing
tokens issued from a pre-existing service account naturally expire; revoking
the Vault lease does not guarantee immediate invalidation of the Kubernetes
JWT. Use short TTLs. For immediate broad revocation of this identity, remove
its RoleBinding; restore access only after resolving the incident.

Before onboarding production callers, verify scheduled refresh, alerts and
Vault backup restore, and give clients an HA Vault endpoint. This pilot
deliberately grants no access to production workload namespaces.
