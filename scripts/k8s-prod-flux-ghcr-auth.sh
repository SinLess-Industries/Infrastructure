#!/usr/bin/env bash
# Install a private GHCR pull credential without placing it in Git.
set -euo pipefail
umask 077

ctx=admin@k8s-prod
ns=flux-system
artifact=ghcr.io/sinless-industries/k8s-prod-manifests:main
secret=ghcr-pull
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

for command in crane kubectl base64 flux; do
  command -v "$command" >/dev/null || { printf 'Missing command: %s\n' "$command" >&2; exit 1; }
done
kubectl --context "$ctx" -n "$ns" get ocirepository flux-system >/dev/null
printf 'GitHub username [Sinless777]: ' >/dev/tty
IFS= read -r username </dev/tty
username=${username:-Sinless777}
[[ "$username" =~ ^[a-zA-Z0-9-]+$ ]] || { echo 'Invalid GitHub username.' >&2; exit 1; }
printf 'GHCR classic PAT (read:packages only, input hidden): ' >/dev/tty
IFS= read -rs token </dev/tty
printf '\n' >/dev/tty
[[ "$token" =~ ^ghp_[a-zA-Z0-9]+$ ]] || { echo 'Expected a GitHub classic PAT.' >&2; exit 1; }

{
  printf '{"auths":{"ghcr.io":{"auth":"'
  printf '%s:%s' "$username" "$token" | base64 -w 0
  printf '"}}}\n'
} >"$tmp/config.json"
unset token
DOCKER_CONFIG="$tmp" crane digest "$artifact" >/dev/null
kubectl --context "$ctx" -n "$ns" create secret generic "$secret" \
  --type=kubernetes.io/dockerconfigjson --from-file=".dockerconfigjson=$tmp/config.json" \
  --dry-run=client -o yaml |
  kubectl --context "$ctx" -n "$ns" apply --server-side --field-manager=ghcr-pull-bootstrap -f -
kubectl --context "$ctx" -n "$ns" patch ocirepository flux-system --type=merge \
  --field-manager=ghcr-pull-bootstrap -p '{"spec":{"secretRef":{"name":"ghcr-pull"}}}'

flux --context "$ctx" -n "$ns" reconcile source oci flux-system --timeout=2m
flux --context "$ctx" -n "$ns" reconcile kustomization flux-system --timeout=2m
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready \
  kustomization/gitops-smoke-namespace kustomization/reconcile-check --timeout=3m
kubectl --context "$ctx" -n gitops-smoke get configmap reconcile-check
