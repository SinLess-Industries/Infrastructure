#!/usr/bin/env bash
set -euo pipefail
umask 077
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
ns=staging-external-secrets
kubectl -n "$ns" wait --for=condition=Ready helmrelease/external-secrets --timeout=240s
kubectl -n "$ns" rollout status deploy/eso-vault-fixture --timeout=120s
n(){ kubectl --request-timeout=12s -n "$ns" "$@"; }
v(){ timeout 25 kubectl --request-timeout=12s -n "$ns" exec deploy/eso-vault-fixture -- sh -ec 'export VAULT_ADDR=http://127.0.0.1:8200 VAULT_TOKEN="$VAULT_DEV_ROOT_TOKEN_ID"; exec vault "$@"' _ "$@"; }
vi(){ timeout 25 kubectl --request-timeout=12s -n "$ns" exec -i deploy/eso-vault-fixture -- sh -ec 'export VAULT_ADDR=http://127.0.0.1:8200 VAULT_TOKEN="$VAULT_DEV_ROOT_TOKEN_ID"; exec vault "$@"' _ "$@"; }
id="eso-probe-$(openssl rand -hex 5)"
allowed="allowed/$id"
denied="outside/$id"
temp=$(mktemp -d)
cleanup(){
  n delete externalsecret "$id" "$id-denied" --ignore-not-found --wait=false >/dev/null || :
  n delete secretstore "$id" --ignore-not-found --wait=false >/dev/null || :
  n delete secret "$id" "$id-denied" --ignore-not-found --wait=false >/dev/null || :
  v delete "auth/kubernetes/role/$id" >/dev/null || :
  v kv metadata delete -mount=secret "$allowed" >/dev/null || :
  v kv metadata delete -mount=secret "$denied" >/dev/null || :
  v policy delete "$id" >/dev/null || :
  rm -rf "$temp"
}
trap cleanup EXIT
a=$(openssl rand -hex 18)
b=$(openssl rand -hex 18)
# Send fixture data on stdin; never print values or put them on a command line.
write_value(){ printf '{"value":"%s"}\n' "$2" | vi kv put -mount=secret "$1" - >/dev/null; }
write_value "$allowed" "$a"
write_value "$denied" "$(openssl rand -hex 18)"
printf 'path "secret/data/%s" { capabilities = ["read"] }\n' "$allowed" | vi policy write "$id" - >/dev/null
if ! v auth list -format=json | jq -e 'has("kubernetes/")' >/dev/null; then
  v auth enable kubernetes >/dev/null
fi
n create token vault-reader --duration=20m | tr -d '\n' >"$temp/reviewer"
n get cm kube-root-ca.crt -o jsonpath='{.data.ca\.crt}' >"$temp/ca"
jq -n --rawfile jwt "$temp/reviewer" --rawfile ca "$temp/ca" '{
  kubernetes_host:"https://kubernetes.default.svc:443", kubernetes_ca_cert:$ca, token_reviewer_jwt:$jwt
}' | vi write auth/kubernetes/config - >/dev/null
rm -f "$temp/reviewer"
v write "auth/kubernetes/role/$id" bound_service_account_names=vault-reader \
  bound_service_account_namespaces="$ns" audience=eso-staging-vault token_policies="$id" token_ttl=10m >/dev/null
n apply -f - <<YAML
apiVersion: external-secrets.io/v1
kind: SecretStore
metadata:
  name: $id
spec:
  provider:
    vault:
      server: http://eso-vault-fixture.staging-external-secrets.svc.cluster.local:8200
      path: secret
      version: v2
      auth:
        kubernetes:
          mountPath: kubernetes
          role: $id
          serviceAccountRef: {name: vault-reader, audiences: [eso-staging-vault]}
---
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: $id
spec:
  refreshInterval: 5s
  secretStoreRef: {name: $id, kind: SecretStore}
  target: {name: $id, creationPolicy: Owner}
  data:
  - secretKey: value
    remoteRef: {key: $allowed, property: value}
---
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: $id-denied
spec:
  refreshInterval: 5s
  secretStoreRef: {name: $id, kind: SecretStore}
  target: {name: $id-denied, creationPolicy: Owner}
  data:
  - secretKey: value
    remoteRef: {key: $denied, property: value}
YAML
kubectl -n "$ns" wait --for=condition=Ready "externalsecret/$id" --timeout=90s
value(){ n get secret "$id" -o jsonpath='{.data.value}' | base64 -d; }
[[ $(value) == "$a" ]]
echo 'External Secrets synced the expected synthetic value.'
write_value "$allowed" "$b"
for i in {1..36}; do
  [[ $(value) != "$b" ]] || break
  [[ $i != 36 ]] || exit 1
  sleep 2
done
echo 'External Secrets picked up the rotated Vault value.'
for i in {1..36}; do
  if n get externalsecret "$id-denied" -o json | jq -e '
    any(.status.conditions[]?;.type=="Ready" and .status=="False" and .reason=="SecretSyncedError")
  ' >/dev/null &&
    n logs deploy/external-secrets --since=4m --tail=500 | jq -sRe --arg name "$id-denied" '
      split("\n") | map(fromjson?) | any(.name==$name and ((.error // "")|test("403|permission denied";"i")))
    ' >/dev/null; then break; fi
  [[ $i != 36 ]] || { n get externalsecret "$id-denied" -o json|jq '.status.conditions'; exit 1; }
  sleep 2
done
[[ -z $(n get secret "$id-denied" --ignore-not-found -o name) ]]
echo 'Vault denied the out-of-policy read, and no Kubernetes Secret was created.'
