# KubeBlocks operator pilot

This app installs the pinned KubeBlocks 1.0.2 controller and the PostgreSQL
1.0.2 add-on from ApeCloud. The operator chart does not include the CRDs.
`upstream-crds.yaml` is the unchanged [official release bundle](https://github.com/apecloud/kubeblocks/releases/download/v1.0.2/kubeblocks_crds.yaml);
SHA-256: `95dab292d5e9c55547bae1eeddbc7ac66e9e823b36b9026f62860ef0be354885`.
It contains only CRDs. Preserve CRDs and do not enable pruning on the Flux
Kustomization. The operator cluster-wide permissions and rendered Helm
manifests should be reviewed before resuming the operator pilot.

Automatic add-on installation is disabled; the PostgreSQL add-on is managed
by its own HelmRelease and waits for the operator. The built-in backup
controller and its default encryption key are not used. Do not configure
KubeBlocks backup credentials or cloud destinations in these manifests.

Validate:

```bash
kubectl kustomize kubernetes/namespaces/kubeblocks-system/kubeblocks >/dev/null
helm show chart kubeblocks --repo https://apecloud.github.io/helm-charts --version 1.0.2
helm show chart postgresql --repo https://apecloud.github.io/helm-charts --version 1.0.2
```

After enabling the operator pilot, verify the CRDs are Established and both
HelmReleases in `kubeblocks-system` are Ready before enabling the database app.
