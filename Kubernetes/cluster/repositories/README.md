# Flux source repositories

All source objects live in the `flux-system` namespace. This directory defines sources, not HelmReleases or app deployments.

- `git/infrastructure.yaml` is the canonical Git source for the existing repository. The bootstrap Kustomization includes it before cluster sync starts. The cluster repositories overlay includes only Helm and OCI so that the source is not managed twice.
- `helm/` contains shared Helm indexes. Select and test supported chart versions when adding HelmReleases.
- `oci/` contains individual chart artifacts with explicit release tags. The Actions Runner Controller sources are the current scale-set charts, not the retired legacy chart layout. Existing runner values need compatibility review before deployment.
- Garage, n8n, Homepage, and Cloudflare Tunnel are supplied as local manifests. No published deployment source was assumed for workload namespaces. Retired services are not included.
- If a HelmRelease is placed outside `flux-system`, point its source reference at `flux-system` (using `chart.spec.sourceRef` for Helm repositories or `chartRef` for OCI repositories). Keep credentials in SOPS and outside these source manifests.

## Helm sources

| Source | Components |
| --- | --- |
| aquasecurity | Trivy Operator |
| cilium | Cilium |
| crowdsec | CrowdSec |
| external-dns | ExternalDNS |
| falco | Falco |
| grafana | Alloy, Beyla, Mimir, Tempo, and Pyroscope |
| grafana-community | Grafana and Loki |
| istio | Istio base, istiod, and ingress gateway |
| keda | KEDA |
| kiali | Kiali Server |
| kubeblocks | KubeBlocks |
| kyverno | Kyverno |
| longhorn | Longhorn |
| nats | NATS |
| nvidia | NVIDIA GPU Operator |
| opencost | OpenCost |
| prometheus-community | kube-prometheus-stack |
| velero | Velero |

## OCI sources

| Source | Chart | Tag |
| --- | --- | --- |
| cert-manager | cert-manager | v1.22.0 |
| flagger | Flagger | 1.45.0 |
| gha-runner-scale-set | GitHub Actions runner scale set | 0.15.1 |
| gha-runner-scale-set-controller | GitHub Actions runner scale-set controller | 0.15.1 |
