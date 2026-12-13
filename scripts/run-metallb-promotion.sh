#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/metallb.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
file=kubernetes/apps/networking/metallb/helmrelease.yaml
fingerprint=$(git rev-parse "$rev:$file" "$rev:scripts/check-staging-metallb.sh" "$rev:scripts/check-metallb-layer2.sh" | sha256sum | cut -d' ' -f1)
[[ $(cat "$d/metallb-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
verify(){
  [[ $(git show "$rev:$file" | yq '.spec.chart.spec.version') == 0.16.2 ]]
  kubectl --request-timeout=12s -n staging-metallb get hr metallb -o json |
    jq -e '.spec.chart.spec.version=="0.16.2" and .status.lastAttemptedRevision=="0.16.2" and
      .spec.values.speaker.enabled==false and .metadata.generation==.status.observedGeneration and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
verify
bash scripts/check-staging-metallb.sh
nix shell nixpkgs#kind -c bash scripts/check-metallb-layer2.sh | tee "$tmp/layer2.log"
grep -Fxq METALLB_L2_ADVERTISER_FAILOVER_PASS "$tmp/layer2.log"
verify
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
printf 'app-scope/v2/metallb:%s' "$rev" >"$tmp/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$tmp/decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=metallb -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/metallb-promoted"
