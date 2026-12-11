# Talos and Flux

Terraform provisions the Talos VMs and bootstraps Kubernetes. Flux will reconcile
approved applications from Git. Cilium is already installed separately; do not
add another Cilium release to the Flux sync until its ownership is migrated.

- `namespaces/<namespace>/`: namespace, apps, and Flux entries together.
- `clusters/k8s-prod/`: production Flux entry point.
- `bootstrap/k8s-prod/`: bootstrap inputs, not reconciled by Flux.
- `app-catalog.yaml`: planning only, never reconciled.

## Where to make a change

- `namespaces/<namespace>/<app>/`: workload and release manifests.
- `namespaces/<namespace>/namespace.yaml`: namespace definition, where managed separately.
- `namespaces/flux-system/kustomizations/<namespace>/`: Flux definitions grouped by the namespaces they manage.
- `namespaces/flux-system/repositories/`: OCI and Helm sources. App builds import their corresponding source directories so existing ownership and live source namespaces stay unchanged.
- `namespaces/flux-system/settings/`: Flux controllers and production root sync.
- `namespaces/flux-system/secrets/`: SOPS-encrypted cluster-shared settings and bootstrap references. Not included in the published bundle.

The production entry point stays at `clusters/k8s-prod/`. Application
manifests remain in their own namespace folders. Sensitive operator recovery
files remain outside Flux. See [shared variables](../docs/kubernetes/domain-variables.md).

## Verify reconciliation

Run `task check:kubernetes` and verify production status with
`flux --context admin@k8s-prod get kustomizations -n flux-system`.
The Flux root consumes the GHCR OCI bundle. No persistent bootstrap
smoke-test resource is required.

See [app conventions](namespaces/README.md) and the [catalog guide](../docs/kubernetes/app-catalog.md)
before adding real workloads.

## Private GHCR pull access

The GHCR package can stay private. On a trusted admin desktop, create an expiring
[GitHub classic PAT](https://github.com/settings/tokens/new) with only
`read:packages` for an account that has read access to the package. Authorize
the token for the organization if it requires SSO. Run:

```bash
bash scripts/k8s-prod-flux-ghcr-auth.sh
```

Paste the token only at the hidden prompt. The script checks the token can pull
the artifact before writing the cluster secret, then verifies that Flux reconciles the root. Rerun it with a replacement before the credential expires.
The bootstrap secret stays out of Git and the OCI artifact. The source manifest
references the secret by name so the binding survives future reconciliation.

## Semaphore, Renovate, and Kiali pilots

The production Flux root lists these pilots in `namespaces/flux-system/kustomizations/`.
Each is suspended so publishing the bundle cannot start it inadvertently. Enable
one child at a time after following its app README; leave unrelated suspended
Flux resources alone.

| App | Before enabling |
| --- | --- |
| [Semaphore](namespaces/semaphore/semaphore/) | Stage the encrypted bootstrap credentials, then run one local read-only test before enrolling hosts. |
| [Renovate](namespaces/automation/renovate/) | Stage the dedicated GitHub credential and run a full dry run. Keep the CronJob suspended until you review that output. |
| [Kiali](namespaces/istio-system/kiali/) | Verify the Istio release, scoped login, and a Prometheus-compatible endpoint that actually contains Istio metrics. |
