#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
k(){ kubectl --request-timeout=15s "$@"; }
n(){ k -n staging-longhorn "$@"; }
a=talos-staging-01 b=talos-staging-worker-01
id="longhorn-test-$(openssl rand -hex 5)"
if [[ ${1:-} == --backup-restore ]]; then
  n get backuptargets.longhorn.io default -o json | jq -e '
    .status.available==true and
    .spec.backupTargetURL=="s3://longhorn-staging@us-east-1/" and
    .spec.credentialSecret=="staging-longhorn-backup-credentials"
  ' >/dev/null
  [[ $(n get secret staging-longhorn-backup-credentials -o jsonpath='{.data.AWS_ENDPOINTS}' | base64 -d) == http://staging-longhorn-backup.staging-longhorn.svc.cluster.local:9000 ]]
fi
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
  local suffix=$1 node=$2 claim=${3:-$id}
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
    command: [sh, -c, 'sleep 1800']
    volumeMounts: [{name: data, mountPath: /fixture}]
  volumes:
  - name: data
    persistentVolumeClaim: {claimName: $claim}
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

if [[ ${1:-} == --backup-restore ]]; then
  target=default
  snap="$id-snapshot"
  backup="backup-$(openssl rand -hex 8)"
  restored="$id-restored"
  pvrestore="$id-restore-pv"
  cleanup_all(){
    n delete pod "$id-a" "$id-b" "$id-restore" --ignore-not-found --wait=false >/dev/null || :
    n delete pvc "$id" "$restored" --ignore-not-found --wait=false >/dev/null || :
    k delete pv "$pvrestore" --ignore-not-found --wait=false >/dev/null || :
    n delete backups.longhorn.io "$backup" --ignore-not-found --wait=false >/dev/null || :
    n delete volumes.longhorn.io "$restored" --ignore-not-found --wait=false >/dev/null || :
  }
  trap cleanup_all EXIT
  n get backuptargets.longhorn.io "$target" -o json | jq -e '.status.available==true and .spec.backupTargetURL=="s3://longhorn-staging@us-east-1/"' >/dev/null
  n apply -f - <<YAML
apiVersion: longhorn.io/v1beta2
kind: Snapshot
metadata:
  name: $snap
spec:
  volume: $pv
  createSnapshot: true
YAML
  kubectl -n staging-longhorn wait --for=jsonpath='{.status.readyToUse}'=true "snapshots.longhorn.io/$snap" --timeout=120s
  n apply -f - <<YAML
apiVersion: longhorn.io/v1beta2
kind: Backup
metadata:
  name: $backup
  labels:
    backup-target: $target
    backup-volume: $pv
spec:
  snapshotName: $snap
  backupMode: full
YAML
  for attempt in {1..90}; do
    obj=$(n get backups.longhorn.io "$backup" -o json)
    state=$(jq -r '.status.state // ""' <<<"$obj")
    case $state in
      Completed) break;;
      Error|Failed|Unknown) jq '.status|{state,error,messages}' <<<"$obj"; exit 1;;
    esac
    [[ $attempt != 90 ]] || { jq '.status|{state,error,messages}' <<<"$obj"; exit 1; }
    sleep 3
  done
  url=$(jq -er '.status.url | select(startswith("s3://longhorn-staging@us-east-1/"))' <<<"$obj")
  echo 'Longhorn staging backup completed. Restoring into a different volume.'
  # The restore must not fall back to the original claim or backing replicas.
  kubectl -n staging-longhorn delete pod "$id-b" --timeout=90s
  kubectl -n staging-longhorn delete pvc "$id" --timeout=90s
  kubectl -n staging-longhorn wait --for=delete "volumes.longhorn.io/$pv" --timeout=120s
  n apply -f - <<YAML
apiVersion: longhorn.io/v1beta2
kind: Volume
metadata:
  name: $restored
spec:
  size: "1073741824"
  fromBackup: "$url"
  backupTargetName: $target
  numberOfReplicas: 2
  dataEngine: v1
  frontend: blockdev
  accessMode: rwo
YAML
  k apply -f - <<YAML
apiVersion: v1
kind: PersistentVolume
metadata:
  name: $pvrestore
spec:
  capacity: {storage: 1Gi}
  accessModes: [ReadWriteOnce]
  persistentVolumeReclaimPolicy: Retain
  storageClassName: ""
  claimRef: {namespace: staging-longhorn, name: $restored}
  csi:
    driver: driver.longhorn.io
    fsType: ext4
    volumeHandle: $restored
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: $restored
  namespace: staging-longhorn
spec:
  storageClassName: ""
  volumeName: $pvrestore
  accessModes: [ReadWriteOnce]
  resources:
    requests: {storage: 1Gi}
YAML
  start restore "$a" "$restored"
  actual=$(n exec "$id-restore" -- sha256sum /fixture/probe.bin | awk '{print $1}')
  [[ $actual == "$expected" ]]
  echo 'Longhorn backup restore passed from the staging object store; SHA-256 matched after the original volume was deleted.'
fi
