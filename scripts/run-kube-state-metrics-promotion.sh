#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/kube-state-metrics.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
file=kubernetes/apps/monitoring/kube-state-metrics/helmrelease.yaml
probe=scripts/check-staging-kube-state-metrics.sh
fingerprint=$(git rev-parse "$rev:$file" "$rev:$probe" | sha256sum | cut -d' ' -f1)
[[ $(cat "$d/kube-state-metrics-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
git show "$rev:$probe" | cmp - "$probe"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
bash "$probe" "$rev" https://prometheus-community.github.io/helm-charts | tee "$tmp/result"
grep -Fxq KUBE_STATE_METRICS_STAGING_PASS "$tmp/result"
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
printf 'app-scope/v1/kube-state-metrics:%s' "$rev" >"$tmp/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$tmp/decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=kube-state-metrics -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/kube-state-metrics-promoted"
