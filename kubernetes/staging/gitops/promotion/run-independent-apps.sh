#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
umask 077
cd "$(dirname "$0")/../../../.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
mode=${1:-regular}
case "$mode" in
  regular) apps=(public-docs homepage qdrant opencost nats semaphore);;
  netbox|longhorn|kiali|keda|falco|velero|external-secrets|cert-manager) apps=("$mode");;
  *) exit 2;;
esac
exec 9>"$d/independent-$mode.lock"
flock -n 9 || exit 0
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
src=$(kubectl --request-timeout=8s -n flux-system get ocirepository private-docs-candidate -o json)
ref=$(jq -er '.status.artifact.metadata["org.opencontainers.image.revision"]' <<<"$src")
[[ $ref =~ ^main@sha256:([a-f0-9]{64})$ ]]
rev=${BASH_REMATCH[1]}
digest=$(jq -er '.status.artifact.revision' <<<"$src")
# Baseline is the verified last shared production release.
base=f39b7bc063f43734f2609a8f49626715c38dd07913c14143f2d3e2f5d9002220
repo=SinLess-Industries/Infrastructure
decision=$(mktemp); trap 'rm -f "$decision"' EXIT
for app in "${apps[@]}"; do
  case "$app" in
    public-docs) paths=(kubernetes/apps/management/public-docs/{workload,service,assets,kustomization}.yaml);;
    homepage) paths=(kubernetes/apps/management/homepage/{workload.yaml,homepage-background.webp});;
    qdrant) paths=(kubernetes/apps/data/qdrant/workload.yaml);;
    opencost) paths=(kubernetes/apps/monitoring/opencost/release.yaml);;
    nats) paths=(kubernetes/apps/data/nats/release.yaml);;
    netbox) paths=(kubernetes/apps/management/netbox/helmrelease.yaml);;
    semaphore) paths=(kubernetes/apps/automation/semaphore/workload.yaml);;
    longhorn) paths=(kubernetes/apps/data/longhorn/helmrelease.yaml);;
    kiali) paths=(kubernetes/apps/monitoring/kiali/helmrelease.yaml);;
    keda) paths=(kubernetes/apps/automation/keda/release.yaml);;
    falco) paths=(kubernetes/apps/security/falco/release.yaml);;
    velero) paths=(kubernetes/apps/data/velero/helmrelease.yaml);;
    cert-manager) paths=(kubernetes/apps/security/cert-manager/helmrelease.yaml);;
    external-secrets) paths=(kubernetes/apps/security/external-secrets/release.yaml);;
  esac
  if [[ $app != public-docs ]]; then paths+=("${paths[0]%/*}/kustomization.yaml"); fi
  fingerprint(){
    local path
    if [[ $app == netbox ]]; then printf "%s\n" "app-scope/v2/netbox"; fi
    for path in "${paths[@]}"; do
      if [[ $app != public-docs && $path == */kustomization.yaml ]] &&
         git diff --quiet bd20f2b0d2ec5e1a4a0c1f934cece0157a517ac33de68d95cc5f0e1aa113e68c "$1" -- "$path"; then
        continue
      fi
      git rev-parse "$1:$path" || return
    done | sha256sum | cut -d' ' -f1
  }
  if ! scripts/check-promotion-manifest-scope.sh "$app" "$rev" "${paths[@]}"; then
    if [[ ! -f "$d/$app-scope-blocked" || $(cat "$d/$app-scope-blocked") != "$rev" ]]; then
      monitoring/staging-release-gate/report-independent.sh "$app" "$rev" fail || true
      printf '%s\n' "$rev" >"$d/$app-scope-blocked"
    fi
    continue
  fi
  if [[ -f "$d/$app-scope-blocked" && ! -f "$d/$app-rejected" ]]; then
    if monitoring/staging-release-gate/report-independent.sh "$app" "$rev" pass; then
      rm -f "$d/$app-scope-blocked"
    fi
  fi
  content=$(fingerprint "$rev")
  previous=$(cat "$d/$app-promoted" 2>/dev/null || fingerprint "$base")
  if [[ $app == netbox && ! -f "$d/$app-promoted" ]]; then previous=; fi
  [[ $content != "$previous" || ( ( $app == longhorn || $app == kiali || $app == keda || $app == falco || $app == velero || $app == external-secrets || $app == cert-manager ) && ! -f "$d/$app-promoted" ) ]] || continue
  [[ ! -f "$d/$app-rejected" || $(cat "$d/$app-rejected") != "$rev" ]] || continue
  kubectl --request-timeout=8s -n flux-system get ks "$app-candidate" -o json | jq -e --arg d "$digest" '.status.lastAttemptedRevision==$d and any(.status.conditions[];.type=="Ready" and .status!="Unknown")' >/dev/null || continue
  probe="scripts/check-$app-candidate.sh"
  if [[ $app == public-docs || $app == homepage ]]; then probe=scripts/check-private-docs-candidate.sh; fi
  if [[ $app == netbox ]]; then probe=scripts/check-netbox-full-candidate.sh; fi
  if ! DOCS_PROBE_APP="$app" "$probe" "$rev"; then
    printf '%s\n' "$rev" >"$d/$app-rejected"
    monitoring/staging-release-gate/report-independent.sh "$app" "$rev" fail || echo "Could not report $app staging result" >&2
    echo "$app failed staging for $rev; continuing with other apps."
    continue
  fi
    if monitoring/staging-release-gate/report-independent.sh "$app" "$rev" pass; then rm -f "$d/$app-rejected" "$d/$app-scope-blocked"; else echo "Could not report $app staging result" >&2; fi
  if [[ $app == netbox ]]; then
    fresh=$(kubectl --request-timeout=8s -n flux-system get ocirepository private-docs-candidate -o json) || continue
    [[ $(jq -er '.status.artifact.revision' <<<"$fresh") == "$digest" &&
       $(jq -er '.status.artifact.metadata["org.opencontainers.image.revision"]' <<<"$fresh") == "$ref" ]] || continue
    printf 'app-scope/v2/netbox:%s' "$rev" >"$decision"
  else
    printf 'app-scope/v1/%s:%s' "$app" "$rev" >"$decision"
  fi
  sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$decision" | base64 -w0)
  if url=$(gh workflow run promote-private-docs.yaml --repo "$repo" --ref main -f "app=$app" -f "candidate=$rev" -f "signature=$sig") &&
     [[ $url =~ /actions/runs/([0-9]+)$ ]] && gh run watch "${BASH_REMATCH[1]}" -R "$repo" --exit-status --interval 5; then
    printf '%s\n' "$content" >"$d/$app-promoted"
  else
    echo "$app was not published; continuing with other apps."
  fi
done
