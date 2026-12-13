#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/kubescape.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
file=kubernetes/apps/security/kubescape/release.yaml
fingerprint=$(git rev-parse "$rev:$file")
[[ $(cat "$d/kubescape-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
expected=$(git show "$rev:$file" | yq '.spec.chart.spec.version')
[[ "$expected" == 1.42.0 ]]
verify(){
  kubectl --request-timeout=12s -n staging-kubescape get hr kubescape -o json |
    jq -e --arg v "$expected" '.spec.chart.spec.version==$v and .status.lastAttemptedRevision==$v and .metadata.generation==.status.observedGeneration and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
verify
bash scripts/check-kubescape-staging.sh
verify
[[ $(git ls-remote origin refs/heads/main|cut -f1) == "$rev" ]] || exit 75
decision=$(mktemp); trap 'rm -f "$decision"' EXIT
printf 'app-scope/v1/kubescape:%s' "$rev" >"$decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=kubescape -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/kubescape-promoted"
