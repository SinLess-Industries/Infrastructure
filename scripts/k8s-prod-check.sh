#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
umask 077
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/terraform/environments/k8s-prod"
envdir="$scratch/terraform/environments/k8s-prod"
cp -P -- "$root"/terraform/environments/k8s-prod/*.tf "$envdir/"
cp -R -- "$root/terraform/environments/k8s-prod/tests" "$envdir/"
cp -- "$root/terraform/providers.tf" "$scratch/terraform/"
if [[ -f "$root/terraform/environments/k8s-prod/.terraform.lock.hcl" ]]; then
  cp -- "$root/terraform/environments/k8s-prod/.terraform.lock.hcl" "$envdir/"
  lock_flag=(-lockfile=readonly)
else
  lock_flag=()
fi
terraform -chdir="$envdir" init -backend=false -input=false "${lock_flag[@]}"
terraform -chdir="$envdir" validate
terraform -chdir="$envdir" test
