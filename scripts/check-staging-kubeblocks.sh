#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
ns=staging-kubeblocks
c=postgres-operator-fixture
pod=$c-postgresql-0
k(){ kubectl --request-timeout=15s "$@"; }
n(){ k -n "$ns" "$@"; }
created=0
cleanup(){ if ((created)); then n delete "cluster.apps.kubeblocks.io/$c" --ignore-not-found --wait=false >/dev/null || true; fi; }
trap cleanup EXIT
kubectl -n "$ns" wait --for=condition=Ready hr/kubeblocks hr/kb-addon-postgresql --timeout=500s
kubectl wait --for=jsonpath='{.status.phase}'=Available clusterdefinition/postgresql --timeout=120s
[[ -z $(n get "cluster.apps.kubeblocks.io/$c" --ignore-not-found -o name) ]]
n apply -f kubernetes/staging/gitops/kubeblocks-check/cluster.yaml; created=1
kubectl -n "$ns" wait --for=jsonpath='{.status.phase}'=Running "cluster.apps.kubeblocks.io/$c" --timeout=420s
kubectl -n "$ns" wait --for=condition=Ready "pod/$pod" --timeout=120s
sql(){ n exec "$pod" -c postgresql -- psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }
sql -c 'CREATE TABLE operator_acceptance (id integer PRIMARY KEY, payload text NOT NULL); INSERT INTO operator_acceptance VALUES (1, md5('"'staging-only'"'));'
signature(){ sql -Atc "SELECT id || ':' || payload FROM operator_acceptance WHERE id=1;"; }
expect=$(signature)
[[ $expect =~ ^1:[a-f0-9]{32}$ ]]
old=$(n get pod "$pod" -o jsonpath='{.metadata.uid}')
pvc=$(n get pod "$pod" -o json | jq -er '.spec.volumes[] | select(.name=="data") | .persistentVolumeClaim.claimName')
src=$(n get pvc "$pvc" -o json | jq -er 'select(.spec.storageClassName=="staging-longhorn-test") | .spec.volumeName')
n delete pod "$pod" --wait=false
for i in {1..85}; do uid=$(n get pod "$pod" -o jsonpath='{.metadata.uid}' 2>/dev/null || true); [[ -z $uid || $uid == "$old" ]] || break; sleep 4; done
[[ -n $uid && $uid != "$old" ]]
kubectl -n "$ns" wait --for=condition=Ready "pod/$pod" --timeout=240s
[[ $(n get pvc "$pvc" -o jsonpath='{.spec.volumeName}') == "$src" ]]
[[ $(signature) == "$expect" ]]
echo KUBEBLOCKS_OPERATOR_PVC_REATTACH_PASS
