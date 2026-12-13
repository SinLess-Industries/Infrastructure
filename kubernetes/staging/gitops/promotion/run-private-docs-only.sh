#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
umask 077
cd "$(dirname "$0")/../../../.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
exec 9>"$d/private-docs-only.lock"
flock -n 9 || exit 0
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
src=$(kubectl --request-timeout=8s -n flux-system get ocirepository private-docs-candidate -o json)
ref=$(jq -er '.status.artifact.metadata["org.opencontainers.image.revision"]' <<<"$src")
[[ $ref =~ ^main@sha256:([a-f0-9]{64})$ ]]
rev=${BASH_REMATCH[1]}
file=kubernetes/apps/management/private-docs/workload.yaml
kustomization=${file%/*}/kustomization.yaml
git cat-file -e "$rev:$file"
git cat-file -e "$rev:$kustomization"
if ! scripts/check-promotion-manifest-scope.sh private-docs "$rev" "$file" "$kustomization"; then
  if [[ ! -f "$d/private-docs-scope-blocked" || $(cat "$d/private-docs-scope-blocked") != "$rev" ]]; then
    monitoring/staging-release-gate/report-independent.sh private-docs "$rev" fail || true
    printf '%s\n' "$rev" >"$d/private-docs-scope-blocked"
  fi
  exit 1
fi
if [[ -f "$d/private-docs-scope-blocked" && ! -f "$d/private-docs-only-rejected" ]]; then
  if monitoring/staging-release-gate/report-independent.sh private-docs "$rev" pass; then
    rm -f "$d/private-docs-scope-blocked"
  fi
fi
if git diff --quiet bd20f2b0d2ec5e1a4a0c1f934cece0157a517ac33de68d95cc5f0e1aa113e68c "$rev" -- "$kustomization"; then
  content=$(git rev-parse "$rev:$file")
else
  content=$(git rev-parse "$rev:$file" "$rev:$kustomization" | sha256sum | cut -d' ' -f1)
fi
[[ ! -f "$d/private-docs-only-submitted" || $(cat "$d/private-docs-only-submitted") != "$content" ]] || exit 0
[[ ! -f "$d/private-docs-only-rejected" || $(cat "$d/private-docs-only-rejected") != "$rev" ]] || exit 0
digest=$(jq -er '.status.artifact.revision' <<<"$src")
kubectl --request-timeout=8s -n flux-system get ks private-docs-candidate -o json | jq -e --arg d "$digest" '.status.lastAttemptedRevision==$d and any(.status.conditions[];.type=="Ready" and .status!="Unknown")' >/dev/null || exit 0
if ! PRIVATE_DOCS_ONLY=1 scripts/check-private-docs-candidate.sh "$rev"; then
  printf '%s\n' "$rev" >"$d/private-docs-only-rejected"
  monitoring/staging-release-gate/report-independent.sh "private-docs" "$rev" fail || echo "Could not report private-docs staging result" >&2
  echo "Private Docs candidate $rev failed; it was not promoted."
  exit 1
fi
  if monitoring/staging-release-gate/report-independent.sh private-docs "$rev" pass; then rm -f "$d/private-docs-only-rejected" "$d/private-docs-scope-blocked"; else echo "Could not report private-docs staging result" >&2; fi
decision=$(mktemp)
trap 'rm -f "$decision"' EXIT
printf 'app-scope/v1/private-docs:%s' "$rev" >"$decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$decision" | base64 -w0)
gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=private-docs -f "candidate=$rev" -f "signature=$sig"
printf '%s\n' "$content" > "$d/private-docs-only-submitted"
