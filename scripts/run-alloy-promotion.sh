#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/alloy.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
path=kubernetes/apps/monitoring/alloy
file=$path/helmrelease.yaml
fingerprint=$(git rev-parse "$rev:$file" "$rev:$path/config.alloy" "$rev:$path/kustomization.yaml" "$rev:$path/kustomizeconfig.yaml" | sha256sum | cut -d' ' -f1)
[[ $(cat "$d/alloy-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
[[ $(git show "$rev:$file" | yq '.spec.chart.spec.version') == 1.16.0 ]]
bash scripts/check-staging-alloy.sh | tee "$tmp/staging.log"
grep -Fxq ALLOY_LOG_AND_METRIC_AFTER_RESTART_PASS "$tmp/staging.log"
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
printf 'app-scope/v1/alloy:%s' "$rev" >"$tmp/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$tmp/decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=alloy -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/alloy-promoted"
