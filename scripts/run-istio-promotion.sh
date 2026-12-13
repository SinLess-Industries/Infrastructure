#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/istio.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
path=kubernetes/apps/networking
fingerprint=$(git rev-parse "$rev:$path/istio-base" "$rev:$path/istiod" | sha256sum | cut -d' ' -f1)
[[ $(cat "$d/istio-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
git archive "$rev" "$path/istio-base" "$path/istiod" kubernetes/apps/flux-system/repositories/istio-system--istio-base kubernetes/apps/flux-system/repositories/istio-system--istiod | tar -xf - -C "$tmp"
verify(){
  local app v
  for app in istio-base istiod; do
    v=$(kustomize build "$tmp/$path/$app" | yq 'select(.kind=="HelmRelease") | .spec.chart.spec.version')
    [[ $v == 1.32.1 ]]
  done
  kubectl --request-timeout=12s -n istio-system get deployment istiod -o json |
    jq -e '.metadata.generation==.status.observedGeneration and (.status.availableReplicas//0)>0 and any(.spec.template.spec.containers[];.image|endswith(":1.32.1"))' >/dev/null
}
verify
bash scripts/check-staging-gateway.sh
verify
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
printf 'app-scope/v1/istio:%s' "$rev" >"$tmp/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$tmp/decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=istio -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/istio-promoted"
