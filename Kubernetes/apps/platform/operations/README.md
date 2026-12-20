# Platform operations

- [Homepage](homepage/): the shared service dashboard. Homepage uses the `operations` namespace. The public route is unchanged. Its Kubernetes discovery permissions remain namespace-scoped.
- [OpenCost](open-cost/): Helm values for cluster cost visibility. This folder move does not change the existing Kubernetes release namespace. OpenCost remains a separate Helm release, not a raw resource in the operations Kustomization.

## Flux layout

The namespace root registers suspended, per-component Flux Kustomizations. Deployable manifests are under each release directory. DNS definitions stay app-owned and reconcile separately.

OpenCost remains in sinless-games as previously configured; Homepage remains in operations. OpenCost routing and access policy wait for its release and Istio base.
