# Apps by namespace

Each app lives in `apps/<namespace>/<app>/` with its own `kustomization.yaml`. Declare shared namespaces once in `namespaces/<namespace>/`. A standalone pilot may own its dedicated namespace in its own directory; never declare a namespace in both places.

To enable an app in production, add its Flux Kustomization under `clusters/k8s-prod/` and list it explicitly in that directory's `kustomization.yaml`. Point it to the app's directory and depend on the namespace Kustomization and any required controllers. Adding files here alone does not enroll the app.

For Flux-managed Secrets, use SOPS with the repo's age and GPG recipients, then enable Flux SOPS decryption on the corresponding app Kustomization. Provision the age identity separately in the cluster; never commit it. Neither the app catalog nor local admin kubeconfigs belong in the sync path.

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
