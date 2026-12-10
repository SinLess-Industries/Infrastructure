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
[[ "$token" =~ ^glc_[[:alnum:]_+=/-]{20,}$ ]] || { echo 'Expected a Grafana Cloud Access Policy token (glc_), not a Grafana service account token.' >&2; exit 1; }
printf '%s' "$token" > "$tmp/token"
unset token
kubectl --context "$ctx" -n "$ns" create secret generic alloy-grafana-cloud \
  --from-file="token=$tmp/token" --dry-run=client -o yaml |
  kubectl --context "$ctx" -n "$ns" apply --server-side --field-manager=alloy-bootstrap -f -
if [[ -n "$(kubectl --context "$ctx" -n "$ns" get deployment alloy --ignore-not-found -o name)" ]]; then
  kubectl --context "$ctx" -n "$ns" rollout restart deployment/alloy
  kubectl --context "$ctx" -n "$ns" rollout status deployment/alloy --timeout=120s
else
  echo 'Secret installed. Alloy can now be resumed through Git.'
fi
