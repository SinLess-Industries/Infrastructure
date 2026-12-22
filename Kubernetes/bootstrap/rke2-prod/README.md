# RKE2 production first-stage sync

This directory records the reviewed resources applied directly during the first
stage. It is intentionally not a child of the old bootstrap Kustomization.
The live source is pinned to an audited commit; advance it deliberately after
review. The local working tree was not pushed.

Flux controllers come from the pinned v2.10.2 bundle under
`Kubernetes/cluster/flux-system`. The existing Helm/OCI source directories were
registered. The repo source, cert-manager chart and Homepage were reconciled.
No ClusterIssuer, public DNS change, Cloudflare tunnel, or gateway was applied.
For Homepage, the ClusterIP service and NetworkPolicy are retained; Istio route
resources are deliberately omitted from its initial internal deployment.

Istio base and istiod use 1.32.2 for Kubernetes 1.37. Istio ingress remains
disabled: its old LoadBalancer pool and 10.10.0.0/16 source range are not this
cluster's network. The existing RKE2-owned Cilium installation must not be
duplicated by the suspended Cilium release.

Next dependencies:
- Use the non-default `truenas-nfs` StorageClass for workloads that explicitly
  need live shared files on TrueNAS. `truenas-nfs.yaml` installs the pinned NFS
  CSI chart and points to `10.42.0.89:/mnt/backups/kubernetes-data`. Existing
  volumes are not migrated. The class retains directories on PVC deletion;
  requested size is not a per-claim NAS quota. Use this export only for trusted
  workloads: all requests map to one NAS identity.
- Longhorn block replicas still use cluster disks, and its backups go to the
  separate `/mnt/backups/longhorn` export. Do not use the live NFS export for
  replicas. Validate storage sizing and recovery before enabling stateful apps.
- Prometheus, NATS, Garage, n8n, and other stateful charts need reviewed
  storage, resource limits, and changes to legacy node labels and chart pins.
- ExternalDNS, cloudflared, issuers and CI runners need individually verified
  credentials and network/egress scope before enabling.
- Aerealith AI, Endless Codex, SinLess Games and SinLess Industries currently
  have namespaces/certificates, but no application deployments in this repo.
  Private docs still has a placeholder image and remains at zero replicas.
  Restore access to the app repos, then verify images and private access.
- Do not copy the general Infrastructure age identity into the cluster;
  use a dedicated application-decryption key or narrowly scoped secrets.
