# Kubernetes application layout

| Folder | Contents |
| --- | --- |
| networking | Istio, Gateway API, MetalLB, LAN gateway, and Cloudflare Tunnel |
| monitoring | Alloy, kube-state-metrics, Kiali, and OpenCost |
| automation | Renovate, Semaphore, KEDA, Karmada, and KubeEdge |
| security | cert-manager, the public issuer, External Secrets, Falco, Kubescape, and the Vault Kubernetes integration |
| data | Longhorn, Velero, KubeBlocks, PostgreSQL, Qdrant, and NATS |
| flux-system | Flux controllers, settings, repository definitions, app reconciliation, and SOPS secrets |
| management | Homepage, dashboard links, NetBox, and public and private docs |
| kube-system | Metrics Server and Consul DNS |
| default | Reserved for the built-in default namespace; no managed workloads |

Put manifests under their group and app name. Register an app by adding its Flux
Kustomization under `flux-system/kustomizations/<group>/`. Keep Helm/OCI
sources in `flux-system/repositories/` and controller settings in
`flux-system/settings/`. Keep managed SOPS Secrets under
`flux-system/secrets/managed/`; neither the age private identity nor
local-only credentials belong in Git.

The folders are the target organization, not a rename of live namespaces.
Namespace manifests and Helm release identities are intentionally preserved
until the corresponding workloads can be migrated safely. See
[the namespace migration plan](../../docs/kubernetes/namespace-migration.md).

## Resource metadata

Use the existing app directories as examples. Add the cluster, environment,
and owner labels under `metadata.sinlessindustries.com/`, and use
`app.kubernetes.io/name` and `app.kubernetes.io/part-of` where applicable.
Record the repo path and resource purpose in the `source` and `description`
annotations under the same custom prefix.

For Kustomize, use `labels` with `includeSelectors: false` and
`commonAnnotations`. For Flux Helm releases, use `spec.commonMetadata` for
chart resources and the chart's pod metadata values for pod templates.
Preserve chart-managed identity labels and never change a selector to add
descriptive metadata. This convention does not opt a workload into Alloy log
collection, scrape discovery, ingress, or any other automation.

Each top-level folder has a `namespace.yaml`. The `default` and
`kube-system` files document Kubernetes-owned namespaces and are not
reconciled by Flux. The four new namespaces will initially be empty.
