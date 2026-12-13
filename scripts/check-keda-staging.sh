#!/usr/bin/env bash
set -euo pipefail
umask 077
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=kubernetes/staging/gitops/keda
n(){ kubectl -n staging-keda --request-timeout=12s "$@"; }
waitns(){ kubectl -n staging-keda wait "$@"; }
kubectl wait --for=condition=Available apiservice/v1beta1.external.metrics.k8s.io --timeout=180s
waitns --for=condition=Ready helmrelease/keda --timeout=240s
for r in secret/keda-probe-auth deploy/keda-probe-nats deploy/keda-probe-worker pod/keda-probe-driver; do
  [[ -z $(n get "$r" --ignore-not-found -o name) ]]
done
temp=$(mktemp -d)
cleanup(){
  n delete scaledobject/keda-probe-worker deployment/keda-probe-worker pod/keda-probe-driver --ignore-not-found --wait=false >/dev/null || :
  n delete deployment/keda-probe-nats service/keda-probe-nats secret/keda-probe-auth configmap/keda-probe-code --ignore-not-found --wait=false >/dev/null || :
  rm -rf "$temp"
}
trap cleanup EXIT
openssl rand -hex 32 | tr -d '\n' >"$temp/token"
n create secret generic keda-probe-auth --from-file=token="$temp/token"
n create configmap keda-probe-code --from-file=queue.py="$d/queue.py"
n apply -f "$d/fixture.yaml"
kubectl -n staging-keda rollout status deploy/keda-probe-nats --timeout=120s
n apply -f "$d/workers.yaml"
waitns --for=condition=Ready pod/keda-probe-driver --timeout=150s
queue(){ n exec keda-probe-driver -- python /fixture/queue.py "$1" keda-probe-nats 4222; }
queue setup
waitns --for=condition=Ready scaledobject/keda-probe-worker --timeout=90s
replicas(){ n get deploy keda-probe-worker -o jsonpath='{.spec.replicas}'; }
[[ $(replicas) == 0 ]]
queue status | jq -e '.num_pending==0 and .num_ack_pending==0 and .ack_floor.consumer_seq==0' >/dev/null
queue publish
for i in {1..50}; do
  if [[ $(replicas) -ge 1 ]] && n get pods -l app=keda-probe-worker -o json | jq -e 'any(.items[];.status.phase=="Running")' >/dev/null; then break; fi
  [[ $i != 50 ]] || { n describe scaledobject keda-probe-worker; exit 1; }
  sleep 2
done
echo 'KEDA activated the worker from zero after 30 synthetic messages arrived.'
for i in {1..50}; do
  if queue status | jq -e '.num_pending==0 and .num_ack_pending==0 and .ack_floor.consumer_seq==30 and .ack_floor.stream_seq==30' >/dev/null; then break; fi
  [[ $i != 50 ]] || { n logs -l app=keda-probe-worker --tail=12; exit 1; }
  sleep 2
done
echo 'JetStream verified all 30 messages acknowledged and no backlog.'
for i in {1..70}; do
  if [[ $(replicas) == 0 ]] && n get pods -l app=keda-probe-worker -o json | jq -e '.items|length==0' >/dev/null; then
    echo 'KEDA scaled back to zero and removed all worker pods.'
    exit 0
  fi
  [[ $i != 70 ]] || exit 1
  sleep 2
done
