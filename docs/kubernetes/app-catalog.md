# Kubernetes catalog guide

The [catalog](../../kubernetes/app-catalog.yaml) records proposed, selected, pilot, and optional applications. These statuses describe choices, not installations. The per-app gate remains the source of truth; don't point Flux at the catalog.

| Wave | Intent |
| --- | --- |
| 0 | Cilium and basic node readiness, pod DNS and connectivity. |
| 1 | Flux, one MetalLB LAN IP for Istio Gateway, and scoped ExternalDNS. Keep the private API and app addresses separate. |
| 2 | External Secrets/OpenBao pilot, Metrics Server, kube-state-metrics, Alloy, Istio Ambient and Kiali pilot, Renovate, and smoke-test and docs candidates. |
| 3 | Longhorn and Velero restore test, Prometheus, KubeBlocks, and stateful pilots such as NetBox, Qdrant and Semaphore. |

The catalog also covers networking, observability, storage, databases and services that remain outside the cluster. Keep recovery dependencies reachable with Talos down. Do not move a stateful service on the strength of a successful backup alone; restore test data first. Keep public app DNS separate from private LAN access and never publish the Kubernetes API merely to make deployment easier.
