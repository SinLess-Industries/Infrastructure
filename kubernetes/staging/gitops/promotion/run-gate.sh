#!/usr/bin/env bash
export PATH=/run/current-system/sw/bin:$PATH
set -euo pipefail
umask 077
cd "$(dirname "$0")/../../../.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
exec 9>"$d/run.lock"
flock -n 9 || exit 0
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ "$(kubectl config current-context)" == admin@k8s-staging ]]
src=$(kubectl --request-timeout=8s -n flux-system get ocirepository private-docs-candidate -o json)
ref=$(jq -er '.status.artifact.metadata["org.opencontainers.image.revision"]' <<<"$src")
[[ $ref =~ ^main@sha256:([a-f0-9]{64})$ ]]
rev=${BASH_REMATCH[1]}
[[ ! -f "$d/last-decision" || $(cat "$d/last-decision") != "$rev" ]] || exit 0
# Let Flux finish reconciling a newly arrived artifact before opening the gate.
sync=$(kubectl --request-timeout=8s -n flux-system get kustomization private-docs-candidate -o json)
digest=$(jq -er '.status.artifact.revision' <<<"$src")
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$sync" >/dev/null; then
    exit 0
fi
pub=$(kubectl --request-timeout=8s -n flux-system get kustomization public-docs-candidate -o json)
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$pub" >/dev/null; then
    exit 0
fi
home=$(kubectl --request-timeout=8s -n flux-system get kustomization homepage-candidate -o json)
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$home" >/dev/null; then
    exit 0
fi
qdrant=$(kubectl --request-timeout=8s -n flux-system get kustomization qdrant-candidate -o json)
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$qdrant" >/dev/null; then
    exit 0
fi
cost=$(kubectl --request-timeout=8s -n flux-system get kustomization opencost-candidate -o json)
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$cost" >/dev/null; then
    exit 0
fi
nats=$(kubectl --request-timeout=8s -n flux-system get kustomization nats-candidate -o json)
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$nats" >/dev/null; then
    exit 0
fi
netbox=$(kubectl --request-timeout=8s -n flux-system get kustomization netbox-candidate -o json)
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$netbox" >/dev/null; then
    exit 0
fi
sem=$(kubectl --request-timeout=8s -n flux-system get kustomization semaphore-candidate -o json)
if ! jq -e --arg digest "$digest" '.status.lastAttemptedRevision==$digest and (.status.conditions[]?|select(.type=="Ready")|.status!="Unknown")' <<<"$sem" >/dev/null; then
    exit 0
fi
export REQUIRE_QDRANT=true REQUIRE_OPENCOST=true REQUIRE_NATS=true REQUIRE_NETBOX=true REQUIRE_SEMAPHORE=true
if ! monitoring/staging-release-gate/check-and-report.sh "$rev"; then
    printf '%s\n' "$rev" >"$d/last-decision"
    echo "Rejected $rev in staging."
    exit 0
fi
# Sign only after the probe has verified this exact revision twice.
printf 'apps-scope/v9-semaphore:%s' "$rev" >"$d/decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$d/decision" | base64 -w0)
gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f "candidate=$rev" -f "signature=$sig"
printf '%s\n' "$rev" >"$d/last-decision"
echo "Submitted staged revision $rev for automatic promotion."
