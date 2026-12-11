# Talos and Flux

Terraform provisions the Talos VMs and bootstraps Kubernetes. Flux will reconcile
approved applications from Git. Cilium is already installed separately; do not
add another Cilium release to the Flux sync until its ownership is migrated.

- `apps/<namespace>/<app>/`: one directory per application.
- `namespaces/<namespace>/`: namespace resources, defined once.
- `clusters/k8s-prod/`: Flux entries organized by concern; dependencies determine apply order.
- `bootstrap/k8s-prod/`: bootstrap inputs, not reconciled by Flux.
- `app-catalog.yaml`: planning only, never reconciled.

## Where to make a change

| Change | Edit |
| --- | --- |
| An app, route, or Helm release | `apps/<namespace>/<app>/` |
| A namespace definition | `namespaces/<namespace>/`, or the owning app when it creates its own namespace |
| Enable, pause, or change dependencies for an app | Its named Flux Kustomization under `clusters/k8s-prod/` |
| Shared domain variables | [Domain variables](../docs/kubernetes/domain-variables.md) |
| App planning, without deploying | `app-catalog.yaml` |

The production Flux groups are `namespaces`, `networking`, `security`,
`observability`, `data`, `automation`, and `apps`. Each file is named after
the live Flux Kustomization. The group names only organize files;
`dependsOn` controls ordering. Do not move an app directory without
updating its Flux path. Keep SOPS sources out of the public OCI bundle.

## Verify reconciliation

Run `task check:kubernetes` and verify production status with
`flux --context admin@k8s-prod get kustomizations -n flux-system`.
The Flux root consumes the GHCR OCI bundle. No persistent bootstrap
smoke-test resource is required.

See [app conventions](apps/README.md) and the [catalog guide](../docs/kubernetes/app-catalog.md)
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

The production Flux root lists these pilots in `clusters/k8s-prod/apps/`, `automation/`, and `observability/`.
Each is suspended so publishing the bundle cannot start it inadvertently. Enable
one child at a time after following its app README; leave unrelated suspended
Flux resources alone.

| App | Before enabling |
| --- | --- |
| [Semaphore](apps/semaphore/semaphore/) | Stage the encrypted bootstrap credentials, then run one local read-only test before enrolling hosts. |
| [Renovate](apps/automation/renovate/) | Stage the dedicated GitHub credential and run a full dry run. Keep the CronJob suspended until you review that output. |
| [Kiali](apps/istio-system/kiali/) | Verify the Istio release, scoped login, and a Prometheus-compatible endpoint that actually contains Istio metrics. |
