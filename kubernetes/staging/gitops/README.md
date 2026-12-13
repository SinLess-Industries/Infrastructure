# Talos staging GitOps
Staging uses its own OCI package and bootstraps using bootstrap/sync.yaml.
Install the Flux v2.9.5 source, Helm and Kustomize controllers using the
staging kubeconfig only. Authenticate the source if the staging OCI package
is private. The staging applier can manage only ConfigMaps in the disposable
flux-staging-smoke namespace; it cannot manage cluster-wide resources, secrets
or any production workload. The existing Karmada and Flagger pilots retain
their separate owners. To onboard an app, add a separate staging overlay with
reviewed RBAC and require validation before publishing it.
