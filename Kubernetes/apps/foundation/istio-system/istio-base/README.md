# Istio base

The HelmRelease uses the shared Istio HelmRepository in flux-system and the existing chart pin (1.24.2). The HelmRelease stores its values inline, including the prod-stable default revision.

The Istio system parent includes `istio-base/kustomization.yaml`, which is the Flux object. It reconciles the `release/` subdirectory containing only the HelmRelease and its Kustomize build file, so it does not try to reconcile itself.

Before enabling reconciliation, create the existing istio-system namespace, verify that the shared Istio chart source is reachable and that the selected Istio version fits the final Kubernetes version, and ensure Flux controllers are ready. The declaration is suspended and not part of the cluster sync. Install Istio base before istiod and ingress.
