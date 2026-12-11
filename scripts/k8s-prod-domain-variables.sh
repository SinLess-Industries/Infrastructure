#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
k(){ kubectl --context admin@k8s-prod "$@"; }
if [ "$#" -eq 0 ]; then set -- flux-system; fi
for ns in "$@"; do
  k get namespace "$ns" >/dev/null
  sops decrypt --output-type json kubernetes/namespaces/flux-system/secrets/cloudflare-domains.sops.yaml |
  jq -e --arg ns "$ns" '
    . as $v
    | if (keys|sort) != (["AEREALITH_DOMAIN","CLOUDFLARE_DOMAINS","ENDLESS_CODEX_DOMAIN","MOBIUS_INFERNIUM_DOMAIN","SINLESS_INDUSTRIES_DOMAIN"]|sort) then error("unexpected keys") else . end
    | if ([to_entries[]|select(.key!="CLOUDFLARE_DOMAINS")|.value]|sort) != ($v.CLOUDFLARE_DOMAINS|split(",")|sort) then error("domain list mismatch") else . end
    | {apiVersion:"v1",kind:"Secret",type:"Opaque",metadata:{name:"cloudflare-domains",namespace:$ns,labels:{"app.kubernetes.io/part-of":"homelab","reconcile.fluxcd.io/watch":"Enabled"}},data:map_values(@base64)}
  ' | k apply --server-side --field-manager=domain-vars -f -
done
