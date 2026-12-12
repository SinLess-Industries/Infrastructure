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

Start with OpenCost into monitoring: validate scrape and billing endpoints
alongside the old instance, switch its private route, then retire the old
instance. Keep the old namespace until its release and resources are gone.
Do not bundle that cutover with a data migration or a cluster networking change.
