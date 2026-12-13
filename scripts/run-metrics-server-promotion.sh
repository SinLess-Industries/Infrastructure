#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/metrics-server.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
file=kubernetes/apps/kube-system/metrics-server/helmrelease.yaml
probe=scripts/check-staging-metrics-server.sh
fingerprint=$(git rev-parse "$rev:$file" "$rev:$probe" | sha256sum | cut -d' ' -f1)
[[ $(cat "$d/metrics-server-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
git show "$rev:$probe" | cmp - "$probe"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
dir=kubernetes/staging/gitops/metrics-server
for f in values.yaml workload.yaml; do git show "$rev:$dir/$f" | cmp - "$dir/$f"; done
git show "$rev:$file" > "$tmp/hr"
kubectl create --dry-run=client -f "$tmp/hr" -o json | jq -e '.spec.chart.spec.version=="3.14.0"' >/dev/null
kubectl -n kube-system get deploy metrics-server -o json | jq -e '
 .spec.template.spec.containers[0].image=="registry.k8s.io/metrics-server/metrics-server:v0.9.0" and
 (.spec.template.spec.containers[0].args | index("--kubelet-certificate-authority=/var/run/secrets/kubernetes.io/serviceaccount/ca.crt") != null) and
 (.spec.template.spec.containers[0].args | index("--kubelet-insecure-tls") == null)' >/dev/null
if kubectl get ns metrics-server-check >/dev/null 2>&1; then echo "Test namespace already in use" >&2; exit 1; fi
kubectl create ns metrics-server-check
trap 'kubectl delete ns metrics-server-check --ignore-not-found --wait=false >/dev/null || :; rm -rf "$tmp"' EXIT
kubectl apply -f "$dir/workload.yaml"
bash "$probe" | tee "$tmp/result"
grep -Fxq METRICS_SERVER_STAGING_PASS "$tmp/result"
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
printf 'app-scope/v1/metrics-server:%s' "$rev" >"$tmp/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$tmp/decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=metrics-server -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" >"$d/metrics-server-promoted"
