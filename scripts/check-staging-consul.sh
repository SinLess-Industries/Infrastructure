#!/usr/bin/env bash
set -euo pipefail
ns=consul-staging
k() { kubectl --kubeconfig "$HOME/.kube/k8s-staging" --context admin@k8s-staging -n "$ns" "$@"; }
export LC_ALL=C
k rollout status statefulset/consul --timeout=5m
k wait --for=condition=Ready pod/dns-client --timeout=120s
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
leader() {
    for pod in consul-0 consul-1 consul-2; do
        if k exec "$pod" -- consul operator raft list-peers -stale 2>/dev/null | awk '$4=="leader" && $5=="true" {print $1}' | grep -Ex 'consul-[012]'; then return; fi
    done
    return 1
}
for i in {1..60}; do
    l=$(leader || true)
    [[ -n "$l" ]] && break
    sleep 2
done
[[ "$l" =~ ^consul-[012]$ ]]
peers=$(k exec "$l" -- consul operator raft list-peers)
[[ $(awk '$5=="true"{n++} END{print n+0}' <<<"$peers") -eq 3 ]]
api=$(k get pod "$l" -o jsonpath='{.status.podIP}')
uid=$(k get pod "$l" -o jsonpath='{.metadata.uid}')
dns=$(k get svc consul-dns -o jsonpath='{.spec.clusterIP}')
tag="failover-$(date +%s)"
registrar=consul-0; [[ "$l" != "$registrar" ]] || registrar=consul-1
printf '{"service":{"id":"%s","name":"%s","address":"192.0.2.42","port":8080}}\n' "$tag" "$tag" | k exec -i "$registrar" -- sh -ec 'f=$(mktemp /tmp/service.json.XXXXXX); trap "rm -f $f" EXIT; cat >"$f"; mv "$f" "$f.json"; trap "rm -f $f.json" EXIT; consul services register "$f.json"'
for i in {1..15}; do
    if k exec dns-client -- timeout 6 nslookup -type=A "$tag.service.consul" "$dns" | grep -E '^Address:?[[:space:]]+192\.0\.2\.42$'; then break; fi
    [[ "$i" -lt 15 ]]; sleep 2
done
printf 'Leader before disruption: %s (%s)\n' "$l" "$api"
k exec dns-client -- sh -c '
  i=0; while [ "$i" -lt 45 ]; do
    if timeout 3 nslookup -type=A "$1.service.consul" "$2" 2>/dev/null | grep -Eq "^Address:?[[:space:]]+192\.0\.2\.42$"; then
      echo "$(date +%s) PASS"
    else
      echo "$(date +%s) MISS"
    fi
    i=$((i+1)); sleep 1
  done
' -- "$tag" "$dns" > "$tmp/probes" &
monitor=$!
for i in {1..15}; do grep -q PASS "$tmp/probes" && break; sleep 1; done
grep -q PASS "$tmp/probes"
started=$(date +%s)
k delete pod "$l" --grace-period=1 --wait=false
new=""
for i in {1..50}; do
    new=$(leader || true)
    if [[ -n "$new" && "$new" != "$l" ]]; then break; fi
    sleep 2
done
[[ -n "$new" && "$new" != "$l" ]]
echo "Replacement leader: $new"
api=$(k get pod "$new" -o jsonpath='{.status.podIP}')
k exec dns-client -- wget -qO- --timeout=3 "http://$api:8500/v1/catalog/service/$tag?consistent" | grep -F '192.0.2.42'
k exec "$new" -- consul kv put "drill/$tag" "$tag"
k exec "$new" -- consul kv get "drill/$tag" | grep -Fx "$tag"
wait "$monitor"
cat "$tmp/probes"
awk -v start="$started" '$1>start && $2=="PASS"{ ok=1 } END{exit !ok}' "$tmp/probes"
printf 'DNS probes missed: %s\n' "$(grep -c ' MISS$' "$tmp/probes" || true)"
k rollout status statefulset/consul --timeout=180s
[[ $(k get pod "$l" -o jsonpath='{.metadata.uid}') != "$uid" ]]
for i in {1..50}; do
    n=$(k exec "$new" -- consul operator raft list-peers 2>/dev/null | awk '$5=="true"{n++} END{print n+0}' || true)
    [[ "$n" == 3 ]] && break
    sleep 2
done
[[ "$n" == 3 ]]
k exec "$registrar" -- consul services deregister -id="$tag"
k exec "$new" -- consul kv delete "drill/$tag"
echo CONSUL_STAGING_LEADER_FAILOVER_PASS
