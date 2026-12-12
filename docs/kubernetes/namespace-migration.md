# Production namespace migration

The app-folder consolidation by itself does not rename any live namespace.
Kubernetes schedules each resource in one namespace; moving a workload requires
creating resources in the destination instead of editing the namespace in place.
Keep Kubernetes-created namespaces, including kube-public and kube-node-lease.

## Rollout order and gates

1. Create the new namespace definitions without changing Flux pruning or deleting
   an old namespace. Preserve pod security for each workload. Do not broaden normal
   access to accommodate Falco, Cilium, or Longhorn node components. Review label
   selectors, RBAC, admission webhooks, NetworkPolicies, service accounts, and
   Helm storage namespaces before moving a chart.
2. Move stateless consumers in small waves. Update service DNS, Homepage widgets,
   Consul registrations, scrape discovery and alerts. Verify service health and
   authorization from inside the cluster and test DNS and trusted HTTPS from the LAN.
   Preserve the separate policy boundary around the public docs tunnel and issuer;
   don't grant it access to private management backends just because files are grouped.
3. Back up and restore-test any stateful service before cutover, particularly NetBox
   and PostgreSQL, Qdrant, Semaphore, NATS JetStream, and Karmada etcd. Restore into
   new claims; do not try to move namespaced claims or assume Helm will adopt them.
   Verify data and clients before changing traffic. Keep the original claims and
   workloads available for rollback.
4. Treat Longhorn/CSI, MetalLB, Istio, cert-manager, Cilium/Talos bootstrap, and
   backup tooling as separate changes. These affect storage or connectivity for
   other apps. Vault role bindings and Kubernetes token issuers must be checked
   before moving their service accounts. A live inventory also includes
   Consul discovery, mesh checks, and restore test namespaces not all owned by
   the production Flux bundle.
5. Only after a wave is verified and rollback is no longer needed, prove there are
   no remaining PVCs, finalizers, consumers, or chart ownership in its old namespace.
   Obtain explicit approval before deleting the namespace or any old data.

The live cluster is not migrated by the folder reorganization. Do not apply a
bulk namespace substitution or remove namespace manifests and let Flux prune them.

## Target namespaces prepared

All nine app folders have a top-level namespace.yaml. The four new empty
namespaces are data, management, networking, and security. Automation, Flux,
monitoring, and the two existing Kubernetes namespaces retain their ownership.
Do not remove a legacy Namespace manifest while a child Kustomization still
imports it. NATS and the PostgreSQL pilot specifically still depend on their
existing namespace manifests.

OpenCost now runs in monitoring, with its own bounded, ephemeral Prometheus.
The existing private URL points to the replacement. Verify that no workloads,
claims, or route references remain before deleting each legacy namespace.
Keep stateful and cluster-networking cutovers separate.

## Flux pruning

Active production Kustomizations prune objects previously in their own inventories
when those objects are removed from Git. This is not a sweep of all cluster
resources. Unmanaged objects and suspended reconcilers are not candidates.
The root sync is configured to orphan resources if the sync itself is deleted.
The active Kustomizations apply prune protection to namespaces, CRDs, and
directly managed PVs/PVCs. Stateful Helm releases and database Cluster resources
also remain protected during migration.

Use separate Git revisions for each retirement. Verify the replacement, move
clients and routes, then remove the old release and wait for Helm uninstall.
Only after inventory and a live discovery check confirm the old namespace has
no remaining workloads, storage, or consumers, remove its prune protection in
an applied revision and then remove the namespace in the next revision.
For a namespace not owned by Flux, first adopt it with a dedicated
Kustomization rather than giving the root an unbounded delete job.
