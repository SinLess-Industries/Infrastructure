# Kubernetes catalog guide

The [catalog](../../kubernetes/app-catalog.yaml) records proposed, selected, pilot, and optional applications. These statuses describe choices, not installations. The per-app gate remains the source of truth; don't point Flux at the catalog.

| Wave | Intent |
| --- | --- |
| 0 | Cilium and basic node readiness, pod DNS and connectivity. |
| 1 | Flux, one MetalLB LAN IP for Istio Gateway, and scoped ExternalDNS. Keep the private API and app addresses separate. |
| 2 | External Secrets/OpenBao pilot, Metrics Server, kube-state-metrics, Alloy, Istio Ambient and Kiali pilot, Renovate, and smoke-test and docs candidates. |
| 3 | Longhorn and Velero restore test, Prometheus, KubeBlocks, and stateful pilots such as NetBox, Qdrant and Semaphore. |

The catalog also covers networking, observability, storage, databases and services that remain outside the cluster. Keep recovery dependencies reachable with Talos down. Do not move a stateful service on the strength of a successful backup alone; restore test data first. Keep public app DNS separate from private LAN access and never publish the Kubernetes API merely to make deployment easier.


## Next stateful pilots

The production root declares suspended Flux entries for all three pilots. Keep
them suspended until Flux is reconciling the intended OCI artifact and a scheduled
Velero R2 backup has completed with volume data. Keep the current instances,
DNS, and clients unchanged during testing.

1. [Qdrant](../../kubernetes/namespaces/data-services/qdrant): seed a disposable
   collection. Take a Qdrant snapshot, include that snapshot in a Velero backup
   to R2, and restore it into a fresh namespace. Compare counts and query results.
   Copying live data files alone does not prove a consistent database backup.
2. [KubeBlocks](../../kubernetes/namespaces/kubeblocks-system/kubeblocks):
   verify the operator and PostgreSQL add-on, then start the independent
   [PostgreSQL pilot](../../kubernetes/namespaces/databases/postgresql-pilot).
   Make a native PostgreSQL backup of sample data, restore into a separate
   database, and compare the rows. Keep the pilot separate from NetBox.
3. [NetBox](../../kubernetes/namespaces/netbox/netbox): supply dedicated PostgreSQL and
   Redis dependencies, then test the private UI and a background job. Prove that
   database and media can be restored together before pointing users at it.

None of these pilots requires a public Gateway route, DNS record, or tunnel.


For Qdrant and NetBox, apply only the pilot's `namespace.yaml` when preparing
prerequisites, so you can provision the SOPS-backed Secrets before enabling
reconciliation. Apply the complete app through Flux, not by bypassing the gates.
The root and Homepage can remain suspended while a known-good OCI artifact is
tested with the smoke-check Kustomization. Do not resume unrelated applications
as part of a pilot rollout.

## Private automation and mesh pilots

- [Semaphore](../../kubernetes/namespaces/semaphore/semaphore) is a fresh private
  installation. Stage its SOPS-backed credentials, then test a local no-op job.
  Keep Proxmox and Talos recovery independent of it.
- [Renovate](../../kubernetes/namespaces/automation/renovate) starts as a suspended
  CronJob. Test the grouped chart and image updates in full dry-run mode before
  allowing pull requests. Keep auto-merge off.
- [Kiali](../../kubernetes/namespaces/istio-system/kiali) is a private, read-only pilot.
  Use the mesh-echo Traffic Graph for the disposable sidecar pilot. Its scoped
  Prometheus backend shows successful requests, expected 404s, and latency.
