# Production namespace recovery, 2026-12-12

Production now uses automation, data, default, flux-system, kube-system,
management, monitoring, networking and security. Kubernetes also owns
kube-public and kube-node-lease. The old namespaces are gone.
Do not resume a suspended Flux sync without checking its rendered namespaces,
dependencies and access rules. Some suspended pilots still refer to legacy
namespaces and must be migrated rather than adopted wholesale.

The Flux root manages production again. Istio, MetalLB and the private gateway
run in networking; cert-manager runs in security; Homepage and both docs sites
run in management. The public tunnel points only to
http://public-docs.management.svc.cluster.local:8080 and ends in a 404 rule.
Private Docs content is intentionally excluded from Git/OCI and is published
separately as the private-docs-site ConfigMap in management from the local
docs/private Jekyll build. Publish the contents of that build with assets
flattened to the two theme files at the web root.

Longhorn and Velero now run in data. The two Longhorn nodes use
/var/mnt/longhorn-extra/production-v2, separate from legacy replica directories.
Nine pod volumes were restored from R2 backup longhorn-r2-daily-20261212100035
(started 10:00 UTC). The twelve legacy PV records retain their volumes; do
not delete, recycle, or re-import legacy replica directories automatically.

* NATS (three JetStream claims), Qdrant, and Semaphore are back on new claims.
* NetBox database and media are restored to management; NetBox is not deployed
  yet. Restore its separate application keys and database credentials or plan
  an explicit rotation. Velero intentionally did not back up Kubernetes Secrets.
* PostgreSQL pilot data in data and Karmada etcd data in automation are
  restored to new claims, but their controllers remain suspended; application
  recovery has not yet been validated. Do not use the temporary PostgreSQL
  recovery ConfigMaps as a production configuration.
* The R2 backup schedule is again enabled daily at 10:00 UTC. The new
  namespace's first scheduled upload must be verified separately.

Before each rollout, verify the target namespace, Helm source, referenced
Secrets, network rules and bound claim. Check the service at the client-facing
endpoint rather than relying only on Deployment readiness.
