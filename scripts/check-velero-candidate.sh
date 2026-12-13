#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ ${1:-} =~ ^[a-f0-9]{64}$ ]]
rev=$1
cd "$(dirname "$0")/.."
version=$(git show "$rev:kubernetes/apps/data/velero/helmrelease.yaml" | sed -n 's/^      version: //p' | tr -d '"')
[[ "$version" =~ ^12[.]2[.](0|[1-9][0-9]*)$ ]]
verify(){
  local digest
  digest=$(kubectl -n flux-system get ocirepository private-docs-candidate -o json |
    jq -er --arg rev "main@sha256:$rev" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$rev)|.status.artifact.revision')
  kubectl -n flux-system get ks velero-candidate -o json | jq -e --arg digest "$digest" '
    .status.lastAppliedRevision==$digest and .metadata.generation==.status.observedGeneration and
    any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
  kubectl -n staging-velero get hr velero -o json | jq -e --arg v "$version" '
    .spec.chart.spec.version==$v and .status.lastAttemptedRevision==$v and
    .metadata.generation==.status.observedGeneration and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
for attempt in {1..48}; do
  if verify; then break; fi
  [[ $attempt != 48 ]] || exit 1
  sleep 5
done
kubectl -n staging-velero get bsl staging-store -o json | jq -e '
  .spec.objectStorage.bucket=="velero-staging" and .spec.objectStorage.prefix=="staging-acceptance" and
  .spec.config.s3Url=="http://staging-velero-store.staging-velero.svc.cluster.local:9000" and
  .spec.credential.name=="staging-velero-credentials" and .status.phase=="Available"
' >/dev/null
bash scripts/check-velero-staging.sh
verify
echo "Velero $version passed staging on $rev."
