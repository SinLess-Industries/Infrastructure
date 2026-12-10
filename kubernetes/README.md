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
