#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
k(){ kubectl --request-timeout=15s "$@"; }
n(){ k -n staging-longhorn "$@"; }
a=talos-staging-01 b=talos-staging-worker-01
id="longhorn-test-$(openssl rand -hex 5)"
trap 'n delete pod "$id-a" "$id-b" --ignore-not-found --wait=false >/dev/null || :; n delete pvc "$id" --ignore-not-found --wait=false >/dev/null || :' EXIT
n apply -f - <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: $id
spec:
  storageClassName: staging-longhorn-test
  accessModes: [ReadWriteOnce]
  resources:
    requests: {storage: 1Gi}
YAML
start(){
  local suffix=$1 node=$2
  n apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: $id-$suffix
spec:
  automountServiceAccountToken: false
  nodeSelector: {kubernetes.io/hostname: $node}
  restartPolicy: Never
  containers:
  - name: check
    image: docker.io/library/busybox:1.37.0
    command: [sh, -c, 'sleep 600']
    volumeMounts: [{name: data, mountPath: /fixture}]
  volumes:
  - name: data
    persistentVolumeClaim: {claimName: $id}
YAML
  kubectl -n staging-longhorn wait --for=condition=Ready "pod/$id-$suffix" --timeout=180s
}
start a "$a"
n exec "$id-a" -- sh -ec 'dd if=/dev/urandom of=/fixture/probe.bin bs=1M count=8; sync' >/dev/null
expected=$(n exec "$id-a" -- sha256sum /fixture/probe.bin | awk '{print $1}')
pv=$(n get pvc "$id" -o jsonpath='{.spec.volumeName}')
for attempt in {1..25}; do
  if n get volumes.longhorn.io "$pv" -o json | jq -e '.status.robustness=="healthy"' >/dev/null; then break; fi
  [[ $attempt != 25 ]] || exit 1
  sleep 4
done
n get replicas.longhorn.io -o json | jq -e --arg vol "$pv" --arg a "$a" --arg b "$b" '[.items[]|select(.spec.volumeName==$vol and .status.currentState=="running")|.spec.nodeID]|sort==([$a,$b]|sort)' >/dev/null
kubectl -n staging-longhorn delete pod "$id-a" --timeout=90s
start b "$b"
actual=$(n exec "$id-b" -- sha256sum /fixture/probe.bin | awk '{print $1}')
[[ $actual == "$expected" ]]
echo 'Longhorn two-node replica placement and cross-node volume reattach passed; SHA-256 matched.'
