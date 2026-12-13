#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/kubeblocks.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
file=kubernetes/apps/data/kubeblocks/helmrelease.yaml
fingerprint=$(git rev-parse "$rev:$file")
[[ $(cat "$d/kubeblocks-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
verify(){
  local app expected
  for app in kubeblocks kb-addon-postgresql; do
    expected=$(APP_NAME="$app" git show "$rev:$file" | APP_NAME="$app" yq -o=json 'select(.metadata.name==strenv(APP_NAME)) | .spec')
    [[ $(jq -r .chart.spec.version <<<"$expected") == 1.0.2 ]]
    kubectl --request-timeout=12s -n staging-kubeblocks get hr "$app" -o json |
      jq -e --argjson expected "$expected" '
        .spec==($expected | .chart.spec.reconcileStrategy //= "ChartVersion") and .status.lastAttemptedRevision=="1.0.2" and
        .status.observedGeneration==.metadata.generation and any(.status.conditions[];.type=="Ready" and .status=="True")
      ' >/dev/null
  done
}
verify
bash scripts/check-staging-kubeblocks.sh
bash scripts/check-staging-postgres.sh
verify
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
printf 'app-scope/v1/kubeblocks:%s' "$rev" >"$tmp/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$tmp/decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=kubeblocks -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/kubeblocks-promoted"
