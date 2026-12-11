# NetBox pilot

The community Helm chart is pinned to `8.4.5` (NetBox `v4.7.7`). The production Flux Kustomization stays suspended until the dependencies below are ready. This pilot uses disposable data only; it has no LAN route, public route, DNS record, or load balancer. The selected pods deny incoming pod traffic; use an authorized Kubernetes port-forward when verifying the deployment.

## Dependencies before activation

- Dedicated Kubernetes Service `netbox-postgresql` in `netbox` (port 5432), backed by a supported PostgreSQL server. Create a database and owning role, both named `netbox`. Do not give that role server superuser or reuse any shared test credentials. Use the eventual dedicated KubeBlocks database only after backup/restore verification; this HelmRelease does not create it. The sibling netbox-dependencies Kustomize app supplies an isolated pilot PostgreSQL instance on Longhorn instead of reusing the KubeBlocks pilot.
- Dedicated authenticated Redis-compatible Service `netbox-kv` in `netbox` (port 6379). Task and cache DBs use indexes 0 and 1. Keep both database services private, admit only required clients, and configure encrypted transport before crossing a trust boundary.
- Provision the following Kubernetes Secrets in namespace `netbox` via a trusted SOPS or equivalent out-of-band workflow. Do not add plaintext manifests, pass real values via Helm, or publish Secret manifests in the OCI bundle.

| Secret | Required keys |
| --- | --- |
| `netbox-config` | `secret_key` (50+ random characters), `api_token_peppers` (JSON object such as one key numbered 1 with a 50+ character random value), and `email_password` (empty for this no-SMTP pilot) |
| `netbox-superuser` | `password` (unique random bootstrap password), `username` (pilot-admin), `email` (empty), `api_token` (leave empty) |
| `netbox-postgresql-auth` | `postgresql-password`, matching the database role |
| `netbox-kv-auth` | `password`, matching the Redis-compatible server |

The sibling dependencies app also requires the SOPS-managed netbox-db-bootstrap Secret with a password key for PostgreSQL initialization. It uses an ephemeral Valkey for this synthetic-data-only pilot; do not rely on it for durable job queues.

Keep the session key and token pepper recoverable outside cluster backups; Velero excludes Secrets. The pilot web and worker share a 1 GiB ReadWriteOnce Longhorn media volume and must run on the same node. The pilot is not highly available.

## Acceptance

1. With all prerequisites verified, enable the production Flux Kustomization source and reconcile. Confirm the HelmRelease and web/worker deployments become Ready and the media claim is bound.
2. Run `kubectl --context admin@k8s-prod -n netbox port-forward --address 127.0.0.1 svc/netbox 18080:80`, then open `http://localhost:18080`. Verify authentication and create a disposable inventory object.
3. Back up PostgreSQL natively and the media volume with Velero. Restore into an isolated namespace, recover the credentials separately, and check that the inventory object and disposable media are present. Do not switch live traffic until both restores pass.

The pilot login (username and password only) is backed up in
`netbox-superuser.sops.yaml`, encrypted with age and GPG. It is excluded from the
Flux bundle. If rebuilding the Kubernetes Secret, add the empty chart-required
fields during the out-of-band apply:

```bash
set -o pipefail
sops decrypt --output-type json kubernetes/namespaces/netbox/netbox/netbox-superuser.sops.yaml |
  jq '.stringData += {email: "", api_token: ""}' |
  kubectl --context admin@k8s-prod apply --server-side -f -
```
