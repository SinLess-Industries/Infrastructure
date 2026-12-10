#!/usr/bin/env bash
set -euo pipefail
umask 077
ctx=admin@k8s-prod
ns=monitoring
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
kubectl --context "$ctx" get namespace "$ns" >/dev/null
printf 'Grafana Cloud access policy token (metrics:write + logs:write, hidden): ' >/dev/tty
IFS= read -rs token </dev/tty
printf '\n' >/dev/tty
[[ "$token" =~ ^[[:alnum:]_+=/-]{24,}$ ]] || { echo 'Token format did not match.' >&2; exit 1; }
printf '%s' "$token" > "$tmp/token"
unset token
kubectl --context "$ctx" -n "$ns" create secret generic alloy-grafana-cloud \
  --from-file="token=$tmp/token" --dry-run=client -o yaml |
  kubectl --context "$ctx" -n "$ns" apply --server-side --field-manager=alloy-bootstrap -f -
echo 'Secret installed. Alloy can now be resumed through Git.'
