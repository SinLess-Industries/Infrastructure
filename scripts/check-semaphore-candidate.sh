#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
root=$(cd "$(dirname "$0")/.." && pwd)
n(){ kubectl -n staging-semaphore "$@"; }
verify(){
  local digest
  digest=$(kubectl -n flux-system get ocirepository private-docs-candidate -o json |
    jq -er --arg rev "main@sha256:$1" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$rev)|.status.artifact.revision')
  kubectl -n flux-system get ks semaphore-candidate -o json |
    jq -e --arg d "$digest" '.status.lastAppliedRevision==$d and .status.observedGeneration==.metadata.generation and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
fixture="stage-semaphore-$(openssl rand -hex 8)"
d=$(mktemp -d); p=; port=
forward(){
  n port-forward --address 127.0.0.1 pod/semaphore-0 :3000 >"$d/ports" 2>&1 & p=$!
  for i in {1..20}; do
    port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 3000$/\1/p' "$d/ports")
    if [[ -n $port ]] && curl -fsS --max-time 2 "http://127.0.0.1:$port/api/ping" >/dev/null; then return 0; fi
    kill -0 "$p"; sleep 1
  done
  cat "$d/ports" >&2
  return 1
}
probe(){ python3 "$root/scripts/staging-semaphore-probe.py" "$1" "$port" "$fixture" "$d/state"; }
cleanup(){
  if [[ -s "$d/state" && -n $port ]]; then probe cleanup || :; fi
  [[ -z $p ]] || kill "$p" 2>/dev/null || :
  n exec semaphore-0 -- sh -c 'test -n "$1" && rm -rf -- "/var/lib/semaphore/$1"' sh "$fixture" >/dev/null 2>&1 || :
  rm -rf "$d"
}
trap cleanup EXIT
verify "$1"
volume=$(n get pvc storage-semaphore-0 -o jsonpath='{.metadata.uid}:{.spec.volumeName}')
[[ $volume == *:staging-semaphore-fixture ]]
uid=$(n get pod semaphore-0 -o jsonpath='{.metadata.uid}')
n exec -i semaphore-0 -- sh -eu -c '
  cd /var/lib/semaphore; mkdir "$1"; cd "$1"
  cat >probe.yml
  git init -q -b main
  git add probe.yml
  git -c user.name=Staging -c user.email=staging@example.invalid commit -qm fixture
' sh "$fixture" <<'YAML'
- name: Semaphore staging acceptance
  hosts: localhost
  connection: local
  gather_facts: false
  tasks:
    - ansible.builtin.debug:
        msg: STAGING_SEMAPHORE_OK
YAML
forward
probe run
kill "$p"; wait "$p" || :; p=; port=
n delete pod semaphore-0 --wait=true --timeout=90s
n wait --for=condition=Ready pod/semaphore-0 --timeout=180s
[[ $(n get pod semaphore-0 -o jsonpath='{.metadata.uid}') != "$uid" ]]
[[ $(n get pvc storage-semaphore-0 -o jsonpath='{.metadata.uid}:{.spec.volumeName}') == "$volume" ]]
forward
probe verify
probe cleanup
rm -f "$d/state"
verify "$1"
echo 'Semaphore authenticated, ran a localhost playbook, and retained its task output after pod replacement.'
