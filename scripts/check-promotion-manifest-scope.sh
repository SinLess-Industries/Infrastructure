#!/usr/bin/env bash
set -euo pipefail
[[ $# -ge 2 && $2 =~ ^[a-f0-9]{64}$ ]]
app=$1 rev=$2; shift 2
# Explicit enrollment baseline: begin watching previously untracked files from this point.
base=bd20f2b0d2ec5e1a4a0c1f934cece0157a517ac33de68d95cc5f0e1aa113e68c
case "$app" in
  private-docs|public-docs|homepage|netbox) ns=management;;
  qdrant|nats|longhorn|velero) ns=data;;
  opencost|kiali) ns=monitoring;;
  keda|semaphore) ns=automation;;
  falco|external-secrets|cert-manager) ns=security;;
  *) exit 2;;
esac
scopes=("kubernetes/apps/$ns/$app" "kubernetes/apps/flux-system/kustomizations/$ns/$app.yaml")
case "$app" in
  public-docs) scopes+=(kubernetes/apps/flux-system/kustomizations/management/public-docs-public.yaml);;
  netbox) scopes+=(kubernetes/apps/management/netbox-dependencies kubernetes/apps/flux-system/kustomizations/management/netbox-dependencies.yaml);;
  opencost) scopes+=(kubernetes/apps/monitoring/opencost-prometheus kubernetes/apps/flux-system/kustomizations/monitoring/opencost-prometheus.yaml);;
  cert-manager) scopes+=(kubernetes/apps/security/cert-manager-namespace kubernetes/apps/flux-system/repositories/cert-manager--cert-manager);;
esac
for repo in "kubernetes/apps/flux-system/repositories/$app"--*; do
  if [[ -d $repo ]]; then scopes+=("$repo"); fi
done
changes=$(git diff --no-renames --name-only "$base" "$rev" -- "${scopes[@]}")
blocked=0
while IFS= read -r path; do
  case "$path" in *.yaml|*.yml|*.json) ;; *) continue;; esac
  allowed=0
  for approved in "$@"; do [[ $path != "$approved" ]] || allowed=1; done
  if ((!allowed)); then
    printf '%s: manifest change requires dedicated staging coverage: %s\n' "$app" "$path" >&2
    blocked=1
  fi
done <<<"$changes"
exit "$blocked"
