# Flux bootstrap

Install Flux controllers and wait for their CRDs before applying this directory. This directory contains the sync manifests, not a controller installer. Confirm a supported Kubernetes/Flux pair before installation; the existing Ansible version pins are not a production compatibility decision.

The public Git source is `SinLess-Games/Infrastructure` on `main`. The sync only reads `Kubernetes/cluster`, which contains the bootstrap status marker, non-secret settings, the encrypted cluster Secret, and a suspended controller reconciliation. It does not recursively apply the app tree. Pruning is disabled for the first rollout.

To use this later, push these manifests through the normal review process and apply the bootstrap directory to the intended cluster only after the Flux controllers are ready. Verify that the GitRepository and Kustomization named `infrastructure` in `flux-system` are Ready. Add explicit child Kustomizations and Helm releases to the cluster entry point when each layer is ready. Supply the SOPS age key out of band before enabling any child that needs encrypted manifests; never commit the private key.

## Shared substitution inputs

The namespace-local Secret `cluster-secrets` defines `AEREALITH_DOMAIN`, `ENDLESS_CODEX_DOMAIN`, `SINLESS_INDUSTRIES_DOMAIN`, and `SINLESS_GAMES_DOMAIN`. A child Flux Kustomization in `flux-system` can reference it using `spec.postBuild.substituteFrom` with `kind: Secret` and `name: cluster-secrets`, once the Secret has been encrypted, reconciled, and made available. Do not put the reference on the same Kustomization that first creates the Secret.

The Secret is encrypted with the age recipient configured in the root SOPS policy. The root Flux Kustomization is configured to decrypt it. Provide the age identity out of band before applying the sync manifests, and add the public PGP recovery recipient when available. Keep private keys outside Git.

## Non-secret cluster settings

The `cluster-settings` ConfigMap records the cluster identity, pod and service CIDRs, in-cluster DNS, default storage class, certificate issuer, and shared ingress gateway. Child Flux Kustomizations in `flux-system` can opt in with `spec.postBuild.substituteFrom` referencing this ConfigMap. Do not put that reference on the Kustomization that first creates it. Ansible and the service manifests remain the source of truth for provisioning; changing this ConfigMap does not reconfigure the cluster.

## Local bootstrap order

1. Confirm the intended Kubernetes context and install a compatible Flux controller release so the `flux-system` namespace and CRDs exist.
2. From the trusted local checkout, create the bootstrap Secret with `kubectl create -f Kubernetes/cluster/sops-age.yaml`. This is a plaintext, Git-ignored file. Do not add it to any Git-synced Kustomization or force-add it to Git.
3. Apply the sync manifests in this bootstrap directory. The root Flux Kustomization uses that Secret to decrypt `cluster-secrets.sops.yaml`. `flux-components` stays suspended until the cluster version and the pinned controller bundle are compatible.

Domain-bearing bootstrap manifests that are applied outside Flux must be rendered first. Set `KUBE_CONTEXT` explicitly and use `Kubernetes/bootstrap/rke2-prod/render-domains.sh <manifest>`, then review the rendered resource before applying it. Flux-managed Kustomizations get the same values with `postBuild.substituteFrom`. Do not change qualified Kubernetes label or annotation keys when changing DNS domains.
