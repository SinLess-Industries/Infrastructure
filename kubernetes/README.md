# Talos and Flux

Terraform provisions the Talos VMs and bootstraps Kubernetes. Flux will reconcile
approved applications from Git. Cilium is already installed separately; do not
add another Cilium release to the Flux sync until its ownership is migrated.

- `apps/<namespace>/<app>/`: one directory per application.
- `namespaces/<namespace>/`: namespace resources, defined once.
- `clusters/k8s-prod/`: explicit production list and reconciliation order.
- `bootstrap/k8s-prod/`: bootstrap inputs, not reconciled by Flux.
- `app-catalog.yaml`: planning only, never reconciled.

## First sync

Run `task check:kubernetes` locally. This configuration initially opts in only
a ConfigMap in the `gitops-smoke` namespace. It does not start a container,
expose an endpoint, or migrate any live apps.

Before [bootstrapping Flux](https://fluxcd.io/flux/installation/bootstrap/), set
up a **private Git remote** for this repo, review what will be pushed, and
confirm the production context `admin@k8s-prod`. Set the bootstrap path to
`kubernetes/clusters/k8s-prod` and keep the default Flux GitRepository name
`flux-system`. When bootstrap generates the `flux-system/` subdirectory,
include it in the root `kustomization.yaml` so Git also manages the controllers
and root sync. Commit that reference and reconcile. Verify with
`flux get kustomizations -n flux-system` and
`kubectl -n gitops-smoke get configmap reconcile-check` on the production context.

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
the artifact before writing the cluster secret, then checks that Flux applies
the smoke test. Rerun it with a replacement before the credential expires.
The bootstrap secret stays out of Git and the OCI artifact. The source manifest
references the secret by name so the binding survives future reconciliation.

## Semaphore, Renovate, and Kiali pilots

The production Flux root lists these pilots in `clusters/k8s-prod/private-app-pilots.yaml`.
Each is suspended so publishing the bundle cannot start it inadvertently. Enable
one child at a time after following its app README; leave unrelated suspended
Flux resources alone.

| App | Before enabling |
| --- | --- |
| [Semaphore](apps/semaphore/semaphore/) | Stage the encrypted bootstrap credentials, then run one local read-only test before enrolling hosts. |
| [Renovate](apps/automation/renovate/) | Stage the dedicated GitHub credential and run a full dry run. Keep the CronJob suspended until you review that output. |
| [Kiali](apps/istio-system/kiali/) | Verify the Istio release, scoped login, and a Prometheus-compatible endpoint that actually contains Istio metrics. |
