# Shared Cloudflare domain variables

SOPS source: `kubernetes/namespaces/flux-system/secrets/cloudflare-domains.sops.yaml`. The file is
outside the Flux OCI bundle and contains no Cloudflare API credential.

| Variable | Value |
| --- | --- |
| `SINLESS_INDUSTRIES_DOMAIN` | `sinlessindustries.com` |
| `MOBIUS_INFERNIUM_DOMAIN` | `mobiusinfernium.com` |
| `ENDLESS_CODEX_DOMAIN` | `endless-codex.com` |
| `AEREALITH_DOMAIN` | `aerealith.com` |

`CLOUDFLARE_DOMAINS` is the comma-separated list of all four.

Flux Kustomizations in `flux-system` can use the variables in manifests
for any namespace. Add `[{kind: Secret, name: cloudflare-domains}]` to
`spec.postBuild.substituteFrom` and reference a variable such as
`${SINLESS_INDUSTRIES_DOMAIN}`.

For runtime use, a container can use
`envFrom: [{secretRef: {name: cloudflare-domains}}]`, after the Secret
is installed in the pod namespace. It is installed in `flux-system`
and `lan-gateway`, but has not been injected into existing pods.
Add or refresh explicitly opted-in namespaces from a trusted checkout:

```sh
bash scripts/k8s-prod-domain-variables.sh flux-system lan-gateway another-namespace
```

When the inventory changes, update the SOPS file and rerun the script for
the consuming namespaces. Pod environment variables update at restart.
No workload needs cluster-wide Secret access.
