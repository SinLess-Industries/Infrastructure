#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
ns=staging-dns-$(date +%s)
binding=$ns
created=0
k(){ kubectl --request-timeout=15s "$@"; }
n(){ k -n "$ns" "$@"; }
cleanup(){
  if ((created)); then k delete clusterrolebinding "$binding" --ignore-not-found >/dev/null || true
    k delete ns "$ns" --wait=false >/dev/null || true
  fi
}
trap cleanup EXIT
k create ns "$ns"; created=1
n create serviceaccount resolver
k create clusterrolebinding "$binding" --clusterrole=system:coredns --serviceaccount="$ns:resolver"
n apply -f kubernetes/staging/gitops/coredns-check/fixtures.yaml
kubectl -n "$ns" rollout status deployment/consul-fixture --timeout=180s
upstream=$(n get svc consul-fixture -o jsonpath='{.spec.clusterIP}')
[[ $upstream =~ ^[0-9.]+$ ]]
cat <<EOF | n create cm resolver --from-file=Corefile=/dev/stdin
.:1053 {
  errors
  ready :8181
  kubernetes cluster.local {
    namespaces $ns
    ttl 0
  }
}
consul:1053 {
  errors
  forward . $upstream:8600
}
EOF
n apply -f kubernetes/staging/gitops/coredns-check/resolver.yaml
kubectl -n "$ns" rollout status deployment/resolver --timeout=180s
kubectl -n "$ns" wait --for=condition=Ready pod/client --timeout=110s
ip=$(n get svc resolver -o jsonpath='{.spec.clusterIP}')
service_ip=$(n get svc consul-fixture -o jsonpath='{.spec.clusterIP}')
test_query(){
  local dns=$1 want=$2
  n exec client -- nslookup "$dns" "$ip" | awk -v expected="$want" '($1=="Address:" || $1=="Address") && ($2==expected || $3==expected){ok=1} END{exit !ok}'
}
ready_count(){
  n get endpointslices -l kubernetes.io/service-name=resolver -o json |jq '[.items[].endpoints[]?|select(.conditions.ready==true)]|length'
}
[[ $(ready_count) == 2 ]]
test_query "consul-fixture.$ns.svc.cluster.local" "$service_ip"
test_query "fixture.service.consul" 192.0.2.42
echo 'Both Kubernetes and forwarded Consul DNS answered with two resolvers.'
n scale deployment/resolver --replicas=1
for i in {1..35}; do
  [[ $(ready_count) == 1 && $(n get pods -l app=resolver -o json|jq '.items|length') == 1 ]] && break
  [[ $i != 35 ]]; sleep 2
done
for i in {1..8}; do
  test_query "consul-fixture.$ns.svc.cluster.local" "$service_ip"
  test_query "fixture.service.consul" 192.0.2.42
done
echo 'Sixteen DNS checks passed with one resolver offline.'
n scale deployment/resolver --replicas=2
kubectl -n "$ns" rollout status deployment/resolver --timeout=120s
[[ $(ready_count) == 2 ]]
echo COREDNS_KUBERNETES_CONSUL_REPLICA_LOSS_PASS
