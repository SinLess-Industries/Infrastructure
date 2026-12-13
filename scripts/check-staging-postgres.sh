#!/usr/bin/env bash
set -euo pipefail
umask 077
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
ns=staging-postgres-check-$(date +%s)
d=$(mktemp -d); created=0
k(){ kubectl --request-timeout=15s "$@"; }
n(){ k -n "$ns" "$@"; }
cleanup(){ if ((created)); then k delete ns "$ns" --wait=false >/dev/null || true; fi; rm -rf "$d"; }
trap cleanup EXIT
k get storageclass staging-longhorn-test -o json | jq -e '.provisioner=="driver.longhorn.io" and .reclaimPolicy=="Delete"' >/dev/null
openssl rand -hex 32 >"$d/password"
k create ns "$ns"; created=1
k label ns "$ns" pod-security.kubernetes.io/enforce=restricted
n create secret generic postgres-fixture --from-file=password="$d/password"
n apply -f kubernetes/staging/gitops/postgres-check/fixture.yaml
roll(){ kubectl -n "$ns" rollout status "sts/$1" --timeout=240s; }
roll source
pod=source-0
old=$(n get pod "$pod" -o jsonpath='{.metadata.uid}')
old_pvc=$(n get pvc data-source-0 -o jsonpath='{.spec.volumeName}')
[[ -n $old_pvc ]]
sql(){ local host=$1; shift; n exec "$host-0" -- psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }
sql source -c 'CREATE TABLE acceptance (id integer PRIMARY KEY, payload text NOT NULL); INSERT INTO acceptance SELECT i, md5(i::text) FROM generate_series(1,1000) AS i;'
signature(){ sql "$1" -Atc "SELECT count(*) || ':' || md5(string_agg(id::text || ':' || payload, ',' ORDER BY id)) FROM acceptance;"; }
expected=$(signature source)
[[ $expected == 1000:* ]]
echo 'PostgreSQL committed and read back 1,000 synthetic rows.'
n delete pod "$pod" --wait=false
for i in {1..60}; do new=$(n get pod "$pod" -o jsonpath='{.metadata.uid}' 2>/dev/null || true); [[ -z $new || $new == "$old" ]] || break; sleep 3; done
[[ -n $new && $new != "$old" ]]
roll source
[[ $(n get pvc data-source-0 -o jsonpath='{.spec.volumeName}') == "$old_pvc" ]]
[[ $(signature source) == "$expected" ]]
echo 'Replacement PostgreSQL pod read the same data from its original volume.'
n exec source-0 -- pg_dump -Fc -U postgres -d postgres >"$d/db.dump"
test -s "$d/db.dump"
n scale sts restore --replicas=1
roll restore
new_pvc=$(n get pvc data-restore-0 -o jsonpath='{.spec.volumeName}')
[[ -n $new_pvc && $new_pvc != "$old_pvc" ]]
[[ $(sql restore -Atc "SELECT to_regclass('public.acceptance') IS NULL;") == t ]]
n exec -i restore-0 -- pg_restore --exit-on-error -U postgres -d postgres <"$d/db.dump"
[[ $(signature restore) == "$expected" ]]
echo POSTGRES_RESTART_AND_NATIVE_RESTORE_PASS
