# Flux CD controller manifests

These files split the official Flux v2.10.2 release installation bundle without changing any Kubernetes resource definitions.

- Core: source, Kustomize, Helm, and notification controllers.
- Optional upstream components included here: image reflector, image automation, and Source Watcher.
- Shared namespaces, RBAC, quotas, policies, and unlabeled CRDs are in separate files. Use the directory Kustomization as the unit of installation, not a controller file on its own.
- This directory is deliberately not in the parent cluster Kustomization. The previous RKE2 1.31 and Flux 2.4 pins are legacy. Confirm and upgrade to a Kubernetes release supported by the pinned Flux release before installing. Do not add this bundle to an active sync path until that compatibility check is complete.
- Install the controllers before applying the sync manifests in Kubernetes/bootstrap. This bundle alone does not create image update automation rules or supply Git credentials, and it does not reconcile application workloads.

Upstream: https://github.com/fluxcd/flux2/releases/download/v2.10.2/install.yaml

Upstream install.yaml SHA-256: 428a968ef6b2bcb3c2b9b99ec03add8cf2384374c2df3fedb2e8c32e3c8fc374
