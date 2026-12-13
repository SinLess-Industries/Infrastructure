#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
ns=flagger-drill-$(date +%s)
d=$(mktemp -d); probe=; created=0
k(){ kubectl --request-timeout=12s "$@"; }
n(){ k -n "$ns" "$@"; }
cleanup(){ [[ -z $probe ]] || kill "$probe" 2>/dev/null || true; if ((created)); then k delete ns "$ns" --wait=false >/dev/null || true; fi; rm -rf "$d"; }
trap cleanup EXIT
k create ns "$ns"; created=1
k label ns "$ns" istio-injection=enabled pod-security.kubernetes.io/enforce=privileged pod-security.kubernetes.io/audit=restricted pod-security.kubernetes.io/warn=restricted
cat <<EOF | n create cm drill-prometheus --from-file=prometheus.yml=/dev/stdin
global:
  scrape_interval: 5s
scrape_configs:
  - job_name: istio-drill
    metrics_path: /stats/prometheus
    dns_sd_configs:
      - names: [canary-envoy.$ns.svc.cluster.local]
        type: A
        port: 15090
    metric_relabel_configs:
      - source_labels: [__name__]
        regex: 'istio_requests_total|istio_request_duration_milliseconds_.*'
        action: keep
EOF
jq --arg url "http://flagger-loadtester.$ns.svc.cluster.local/" --arg prom "http://drill-prometheus.$ns.svc.cluster.local:9090" '
   (.items[]|select(.kind=="Canary")|.spec.analysis.webhooks[].url)=$url |
   (.items[]|select(.kind=="Canary")|.spec.metricsServer)=$prom
' kubernetes/staging/gitops/flagger-check/fixture.json | n apply -f -
kubectl -n "$ns" rollout status deployment/drill-prometheus --timeout=180s
if ! kubectl -n "$ns" rollout status deployment/flagger-loadtester --timeout=240s; then
  n get pods -o wide
  n get events --sort-by=.lastTimestamp | tail -20
  exit 1
fi
phase(){ n get canary podinfo -o jsonpath='{.status.phase}'; }
wait_phase(){
 local target=$1 i
 for i in {1..65}; do [[ $(phase) == "$target" ]] && return; sleep 3; done
 n describe canary podinfo | tail -22
 return 1
}
wait_phase Initialized
kubectl -n "$ns" rollout status deployment/podinfo-primary --timeout=120s
kubectl -n "$ns" exec deploy/flagger-loadtester -c loadtester -- sh -c 'while :; do if curl -fsS --max-time 3 http://podinfo:9898/readyz >/dev/null; then echo OK; else echo FAIL; fi; sleep 1; done' >"$d/probes" 2>"$d/probe-errors" & probe=$!
for i in {1..20}; do grep -qx OK "$d/probes" && break; sleep 1; done
grep -qx OK "$d/probes"
n patch canary podinfo --type=json -p='[{"op":"replace","path":"/spec/analysis/webhooks/0/metadata/cmd","value":"echo FLAGGER_INTENTIONAL_REJECTION; exit 1"}]'
n set env deployment/podinfo PODINFO_UI_MESSAGE=flagger-rejected-candidate
wait_phase Failed
n logs deploy/flagger-loadtester -c loadtester --tail=120 | grep -F FLAGGER_INTENTIONAL_REJECTION >/dev/null
n get deployment podinfo-primary -o json | jq -e 'all(.spec.template.spec.containers[].env[]?; .value!="flagger-rejected-candidate")' >/dev/null
echo 'Flagger rejected the bad candidate and preserved the original primary.'
n patch canary podinfo --type=json -p='[{"op":"replace","path":"/spec/analysis/webhooks/0/metadata/cmd","value":"curl -fsS --max-time 3 http://podinfo-canary:9898/readyz"}]'
n set env deployment/podinfo PODINFO_UI_MESSAGE=flagger-healthy-candidate
wait_phase Succeeded
n get deployment podinfo-primary -o json | jq -e 'any(.spec.template.spec.containers[].env[]?; .value=="flagger-healthy-candidate")' >/dev/null
kill -0 "$probe"
! grep -qx FAIL "$d/probes"
printf 'Successful availability probes: %s\n' "$(grep -cx OK "$d/probes")"
echo FLAGGER_ROLLBACK_PROMOTION_AND_AVAILABILITY_PASS
