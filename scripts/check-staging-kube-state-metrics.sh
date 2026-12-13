#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
k(){ kubectl --context admin@k8s-staging "$@"; }
[[ "$(kubectl config current-context)" == admin@k8s-staging && $# == 2 && $1 =~ ^[0-9a-f]{64}$ ]]
rev=$1; ref="$2"
app=kubernetes/apps/monitoring/kube-state-metrics/helmrelease.yaml
ns=ksm-check
export PATH=/run/current-system/sw/bin:$PATH
t=$(mktemp -d); owned=no; pf=
cleanup(){ [[ -z "$pf" ]] || kill "$pf" 2>/dev/null || :; if [[ "$owned" == yes ]]; then helm uninstall staging-ksm -n "$ns" --kube-context admin@k8s-staging --ignore-not-found >/dev/null || :; k delete ns "$ns" --ignore-not-found --wait=false >/dev/null || :; fi; rm -rf "$t"; }
trap cleanup EXIT
git show "$rev:$app" >"$t/hr"
kubectl create --dry-run=client -f "$t/hr" -o json | jq -e '.spec.chart.spec.chart=="kube-state-metrics" and .spec.chart.spec.version=="9.1.1"' >/dev/null
kubectl create --dry-run=client -f "$t/hr" -o json | jq '.spec.values | . + {namespaces:"ksm-check"}' >"$t/values"
k create namespace "$ns"; owned=yes
helm upgrade --install staging-ksm kube-state-metrics --repo "$ref" --version 9.1.1 -f "$t/values" -n "$ns" --kube-context admin@k8s-staging --wait --timeout 4m
svc=$(k -n "$ns" get svc -l app.kubernetes.io/instance=staging-ksm -o json | jq -er '.items | select(length==1) | .[0].metadata.name')
k -n "$ns" port-forward --address 127.0.0.1 "svc/$svc" :8080 >"$t/ports" 2>&1 & pf=$!
for i in {1..25}; do port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> .*/\1/p' "$t/ports"); [[ "$port" =~ ^[0-9]+$ ]] && break; sleep 1; done
[[ "$port" =~ ^[0-9]+$ ]]
k -n "$ns" create deployment state-probe --replicas=0 --image=docker.io/library/busybox:1.37.0@sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec -- sh -c 'sleep infinity'
scrape(){ curl --fail --silent --max-time 5 "http://127.0.0.1:$port/metrics" >"$t/metrics"; }
check(){ scrape && grep -E "^$1\\{.*deployment=\"state-probe\".*\\} $2([.]0+)?$" "$t/metrics"; }
until_check(){ for i in {1..40}; do if check "$@"; then return; fi; sleep 2; done; return 1; }
until_check kube_deployment_spec_replicas 0
k -n "$ns" scale deploy/state-probe --replicas=1
k -n "$ns" rollout status deploy/state-probe --timeout=180s
until_check kube_deployment_spec_replicas 1
until_check kube_deployment_status_replicas_available 1
grep -E '^kube_pod_status_phase\{.*pod="state-probe-[^"]+".*\} 1$' "$t/metrics" >/dev/null
k -n "$ns" delete deploy state-probe --wait=true
for i in {1..40}; do
  if scrape && ! grep -E '^kube_deployment_spec_replicas\{.*deployment="state-probe"' "$t/metrics"; then echo KUBE_STATE_METRICS_STAGING_PASS; exit 0; fi
  sleep 2
done
exit 1
