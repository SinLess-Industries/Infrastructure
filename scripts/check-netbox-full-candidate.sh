#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ "$(kubectl config current-context)" == admin@k8s-staging && $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
rev=$1
paths=(scripts/check-netbox-candidate.sh scripts/check-staging-netbox-queue.sh kubernetes/staging/gitops/netbox-queue-check/fixture.yaml)
for p in "${paths[@]}"; do git show "$rev:$p" | cmp - "$p"; done
k(){ kubectl --context admin@k8s-staging "$@"; }
ns=netbox-queue-check
t=$(mktemp -d)
owned=no
cleanup(){ if [[ "$owned" == yes ]]; then k delete ns "$ns" --ignore-not-found --wait=false >/dev/null || :; fi; rm -rf "$t"; }
trap cleanup EXIT
image=$(k -n staging-netbox get deploy netbox-worker -o jsonpath='{.spec.template.spec.containers[0].image}')
[[ "$image" =~ ^ghcr\.io/netbox-community/netbox:v4\.7\.[0-9]+(@sha256:[a-f0-9]{64})?$ ]]
echo "NetBox queue verification for $rev ($image)"
k create namespace "$ns"
owned=yes
sed "s|ghcr.io/netbox-community/netbox:v4.7.7|$image|" "${paths[2]}" > "$t/fixture.yaml"
for key in password db django; do openssl rand -hex 40 | tr -d '\n' > "$t/$key"; done
k -n "$ns" create secret generic queue-auth --from-file=password="$t/password" --from-file=db="$t/db" --from-file=django="$t/django" >/dev/null
rm -f "$t/password" "$t/db" "$t/django"
k apply -f "$t/fixture.yaml"
k -n "$ns" wait --for=condition=Ready pod/netbox-runner --timeout=240s
[[ "$(k -n "$ns" get pod netbox-runner -o jsonpath='{.spec.containers[0].image}')" == "$image" ]]
timeout 22m bash scripts/check-staging-netbox-queue.sh | tee "$t/drill.log"
grep -Fxq NETBOX_STAGING_JOB_SURVIVED_QUEUE_RESTART "$t/drill.log"
[[ "$(k -n staging-netbox get deploy netbox-worker -o jsonpath='{.spec.template.spec.containers[0].image}')" == "$image" ]]
scripts/check-netbox-candidate.sh "$rev"
