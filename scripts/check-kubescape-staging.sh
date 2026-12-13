#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
ns=staging-kubescape-fixture
d=$(mktemp -d); p=; created=0; identity=0
k(){ kubectl --request-timeout=12s "$@"; }
cleanup(){ [[ -z $p ]] || kill "$p" 2>/dev/null || true; if ((identity)); then k -n staging-kubescape delete rolebinding,role,sa staging-scan-probe --ignore-not-found --wait=false >/dev/null || true; fi; if ((created)); then k delete ns "$ns" --wait=false >/dev/null; fi; rm -rf "$d"; }
trap cleanup EXIT
kubectl -n staging-kubescape wait --for=condition=Ready hr/kubescape --timeout=240s
k -n staging-kubescape get configmap operator -o json | jq -e --arg ns "$ns" '.data["config.json"]|fromjson|.includeNamespaces==$ns'
k create ns "$ns"; created=1
k label ns "$ns" pod-security.kubernetes.io/enforce=restricted
cat <<'YAML' | k -n "$ns" apply -f -
apiVersion: apps/v1
kind: Deployment
metadata: {name: resource-limits-probe}
spec:
  replicas: 1
  selector: {matchLabels: {app: resource-limits-probe}}
  template:
    metadata: {labels: {app: resource-limits-probe}}
    spec:
      automountServiceAccountToken: false
      securityContext: {runAsNonRoot: true, runAsUser: 101, seccompProfile: {type: RuntimeDefault}}
      containers:
      - name: web
        image: docker.io/nginxinc/nginx-unprivileged@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: [ALL]}}
        resources: {requests: {cpu: 10m, memory: 32Mi}}
YAML
kubectl -n "$ns" rollout status deployment/resource-limits-probe --timeout=100s
kubectl -n staging-kubescape port-forward --address 127.0.0.1 svc/operator :4002 >"$d/port" 2>&1 & p=$!
for i in {1..15}; do port=$(sed -n 's/^Forwarding from 127[.]0[.]0[.]1:\([0-9]*\) -> 4002$/\1/p' "$d/port"); [[ -z $port ]] || break; sleep 1; done
[[ $port =~ ^[0-9]+$ ]]
k -n staging-kubescape create sa staging-scan-probe; identity=1
k -n staging-kubescape create role staging-scan-probe --verb=create --resource=operatorcommands.kubescape.io
k -n staging-kubescape create rolebinding staging-scan-probe --role=staging-scan-probe --serviceaccount=staging-kubescape:staging-scan-probe
scan(){
  local token
  token=$(k -n staging-kubescape create token staging-scan-probe --audience=kubescape.io --duration=10m)
  printf 'header = "Authorization: Bearer %s"\n' "$token" | curl --config - -fsS --max-time 12 -X POST -H 'Content-Type: application/json' --data '{"commands":[{"commandName":"kubescapeScan","args":{"scanV1":{"submit":true}}}]}' "http://127.0.0.1:$port/v1/triggerAction";
}
summary=deployment-resource-limits-probe
check_result(){
  local expected=$1 newer=${2:-} result
  for i in {1..52}; do
    if result=$(k -n "$ns" get workloadconfigurationscansummaries "$summary" -o json 2>/dev/null) &&
        jq -e --arg state "$expected" --arg newer "$newer" '
          (.metadata.resourceVersion != $newer) and
          any(.spec.controls[]; .controlID=="C-0270" and .status.status==$state)
        ' <<<"$result" >/dev/null; then
      jq -r .metadata.resourceVersion <<<"$result"
      return
    fi
    sleep 3
  done
  return 1
}
old=$(k -n "$ns" get workloadconfigurationscansummaries "$summary" -o jsonpath='{.metadata.resourceVersion}' 2>/dev/null || true)
scan
failed_revision=$(check_result failed "$old")
echo 'Kubescape flagged missing resource limits (C-0270).'
k -n "$ns" set resources deployment/resource-limits-probe --containers=web --limits=cpu=150m,memory=96Mi
kubectl -n "$ns" rollout status deployment/resource-limits-probe --timeout=100s
scan
check_result passed "$failed_revision" >/dev/null
echo KUBESCAPE_FINDING_AND_REMEDIATION_PASS
