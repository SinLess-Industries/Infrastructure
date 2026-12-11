#!/usr/bin/env bash
set -euo pipefail
umask 077
root=$(git rev-parse --show-toplevel)
cd "$root"
inv=kubernetes/namespaces/kube-system/consul-dns/talos-services.json
ca=monitoring/vault-consul/vault-consul-ca.crt
k(){ kubectl --context admin@k8s-prod "$@"; }
ccfg(){ sops decrypt --output-type json secret-configs/consul-management.sops.yaml | jq -er '"header = \"X-Consul-Token: "+.SecretID+"\""'; }
co(){ ccfg | curl --http1.1 -fsS --max-time 12 --cacert "$ca" --config - "${@:3}" "https://10.42.0.$1:8501/v1/$2"; }
w=$(mktemp -d); trap 'rm -rf -- "$w"' EXIT
for row in $(jq -r '.[]|[.name,.namespace,.service,.port]|join(",")' "$inv"); do
  IFS=, read -r name ns svc port <<<"$row"
  k -n "$ns" get svc "$svc" -o json | jq -e --argjson p "$port" 'any(.spec.ports[];.port==$p)' >/dev/null
  k -n "$ns" get endpointslice -l "kubernetes.io/service-name=$svc" -o json | jq -e 'any(.items[].endpoints[]?;.conditions.ready==true)' >/dev/null
done
p=$(co 249 acl/policy/name/talos-dns-services | jq -er .ID)
jq -n --slurpfile sv "$inv" '{Name:"talos-dns-services",Description:"DNS read-only for approved private services",Rules:("node_prefix \"\" { policy = \"read\" }\n"+(["consul","homelab-prometheus"]+($sv[0]|map(.name))|map("service \""+.+"\" { policy = \"read\" }")|join("\n")))}' > "$w/dns"
co 249 "acl/policy/$p" -X PUT --json @"$w/dns" >/dev/null
for row in $(jq -r '.[]|[.name,.namespace,.service,.port]|join(",")' "$inv"); do
  IFS=, read -r name ns svc port <<<"$row"
  addr=$(k -n "$ns" get svc "$svc" -o jsonpath='{.spec.clusterIP}')
  if [ "$addr" = None ]; then
    addr=$(k -n "$ns" get endpointslice -l "kubernetes.io/service-name=$svc" -o json | jq -er '[.items[]|select(.addressType=="IPv4")|.endpoints[]|select(.conditions.ready==true)|.addresses[]]|unique|if length==1 then .[0] else error("expected a single ready headless endpoint") end')
  fi
  [[ "$addr" =~ ^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+$ ]]
  jq -n --arg id "talos-$name" --arg name "$name" --arg address "$addr" --arg ns "$ns" --arg svc "$svc" --argjson port "$port"     '{ID:$id,Name:$name,Address:$address,Port:$port,Tags:["talos","k8s-prod","kubernetes-only"],Meta:{cluster:"k8s-prod",namespace:$ns,kubernetes_service:$svc}}' > "$w/svc"
  for n in 248 249 250; do co "$n" agent/service/register -X PUT --json @"$w/svc" >/dev/null; done
  echo "$name.service.consul -> $addr:$port ($svc.$ns.svc.cluster.local)"
done
