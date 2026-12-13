#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/flagger.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
app=kubernetes/apps/automation/flagger
child=kubernetes/apps/flux-system/kustomizations/automation/flagger.yaml
fingerprint=$(git rev-parse "$rev:$app" "$rev:$child" "$rev:scripts/check-staging-flagger.sh" "$rev:kubernetes/staging/gitops/flagger-check" | sha256sum | cut -d' ' -f1)
[[ $(cat "$d/flagger-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
kubectl -n flagger-system get deploy flagger -o json | jq -e '
 .metadata.generation==.status.observedGeneration and (.status.availableReplicas//0)>0 and any(.spec.template.spec.containers[];.image=="ghcr.io/fluxcd/flagger:1.45.0")' >/dev/null
bash scripts/check-staging-flagger.sh | tee "$tmp/drill.log"
grep -Fxq FLAGGER_ROLLBACK_PROMOTION_AND_AVAILABILITY_PASS "$tmp/drill.log"
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
printf 'app-scope/v1/flagger:%s' "$rev" >"$tmp/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$tmp/decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=flagger -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/flagger-promoted"
