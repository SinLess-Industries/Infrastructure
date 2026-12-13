#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
ns=staging-alloy-$(date +%s)
d=$(mktemp -d); made=0
k(){ kubectl --request-timeout=15s "$@"; }
n(){ k -n "$ns" "$@"; }
cleanup(){ if ((made)); then k delete ns "$ns" --wait=false >/dev/null || true; fi; rm -rf "$d"; }
trap cleanup EXIT
k create ns "$ns"; made=1
base=kubernetes/staging/gitops/alloy-check
n create cm alloy-fixture --from-file=config.alloy="$base/config.alloy"
n create cm signals --from-file=metrics="$base/metrics"
n apply -f "$base/fixtures.yaml"
for dep in prometheus loki alloy fixture; do kubectl -n "$ns" rollout status deployment/"$dep" --timeout=240s; done
kubectl -n "$ns" wait --for=condition=Ready pod/client --timeout=120s
http(){ n exec client -- curl --max-time 10 --retry 1 -fsS "$@"; }
until_good(){ for i in {1..30}; do if "$@"; then return 0; fi; sleep 3; done; return 1; }
loki_marker(){
  local marker=$1 msg=$2
  local start end
  start=$(date +%s%N)
  end=$((start+120000000000))
  printf '{"streams":[{"stream":{"job":"alloy-fixture"},"values":[["%s","%s"]]}]}' "$start" "$msg" >"$d/line"
  n exec -i client -- curl --max-time 10 -fsS -H 'Content-Type: application/json' --data-binary @- http://alloy:3500/loki/api/v1/push <"$d/line"
  until_good log_seen "$msg" "$((start-1000000000))" "$end"
}
log_seen(){ http -G http://loki:3100/loki/api/v1/query_range --data-urlencode "query={job=\"alloy-fixture\"} |= \"$1\"" --data-urlencode "start=$2" --data-urlencode "end=$3" | jq -e '.data.result|length>0' >/dev/null; }
metric_seen(){ http -G http://prometheus:9090/api/v1/query --data-urlencode "query=alloy_test_value{phase=\"$1\"}" | jq -e --arg val "$2" 'any(.data.result[]?;.value[1]==$val)' >/dev/null; }
until_good metric_seen before 41
loki_marker before "alloy-before-$ns"
echo 'Prometheus received the metric and Loki received the log through Alloy.'
old=$(n get pod -l app=alloy -o json|jq -er '.items[0].metadata.uid')
n delete pod -l app=alloy --wait=false
for i in {1..55}; do
  new=$(n get pod -l app=alloy -o json | jq -r '[.items[]|select(.metadata.deletionTimestamp==null)][0].metadata.uid // empty')
  [[ -z $new || $new == "$old" ]] || break
  sleep 2
done
[[ -n $new && $new != "$old" ]]
kubectl -n "$ns" rollout status deployment/alloy --timeout=180s
printf '# TYPE alloy_test_value gauge\nalloy_test_value{phase="after"} 42\n' > "$d/metrics"
n create cm signals --from-file=metrics="$d/metrics" --dry-run=client -o yaml | n apply -f -
kubectl -n "$ns" rollout restart deployment/fixture
kubectl -n "$ns" rollout status deployment/fixture --timeout=140s
until_good metric_seen after 42
loki_marker after "alloy-after-$ns"
echo ALLOY_LOG_AND_METRIC_AFTER_RESTART_PASS
