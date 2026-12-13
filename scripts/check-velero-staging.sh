#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
stage=staging-velero
id=$(openssl rand -hex 4)
src=staging-velero-src-$id
dst=staging-velero-dst-$id
backup=staging-fixture-$id
k(){ kubectl --request-timeout=15s "$@"; }
v(){ k -n "$stage" "$@"; }
cleanup(){
  v delete restores.velero.io "$backup" --ignore-not-found --wait=false >/dev/null || :
  if [[ -n $(v get backups.velero.io "$backup" --ignore-not-found -o name) ]]; then
    v create -f - >/dev/null <<YAML || :
apiVersion: velero.io/v1
kind: DeleteBackupRequest
metadata:
  generateName: $backup-
spec:
  backupName: $backup
YAML
  fi
  k delete namespace "$src" "$dst" --ignore-not-found --wait=false >/dev/null || :
}
trap cleanup EXIT
kubectl -n "$stage" wait --for=condition=Ready hr/velero --timeout=300s
kubectl -n "$stage" wait --for=jsonpath='{.status.phase}'=Available backupstoragelocation/staging-store --timeout=120s
kubectl -n "$stage" rollout status ds/node-agent --timeout=120s
for ns in "$src" "$dst"; do
  k create namespace "$ns"
  k label namespace "$ns" pod-security.kubernetes.io/enforce=baseline
done
k -n "$src" apply -f - <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: fixture
spec:
  storageClassName: staging-longhorn-test
  accessModes: [ReadWriteOnce]
  resources:
    requests: {storage: 1Gi}
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fixture
spec:
  replicas: 1
  selector:
    matchLabels: {app: velero-fixture}
  template:
    metadata:
      labels: {app: velero-fixture}
      annotations:
        backup.velero.io/backup-volumes: data
    spec:
      automountServiceAccountToken: false
      nodeSelector: {kubernetes.io/hostname: talos-staging-worker-01}
      containers:
      - name: app
        image: docker.io/library/busybox:1.37.0
        command: [sleep, "1800"]
        volumeMounts: [{name: data, mountPath: /fixture}]
        securityContext:
          allowPrivilegeEscalation: false
          capabilities: {drop: [ALL]}
      volumes:
      - name: data
        persistentVolumeClaim: {claimName: fixture}
YAML
kubectl -n "$src" rollout status deploy/fixture --timeout=180s
k -n "$src" exec deploy/fixture -- sh -ec 'dd if=/dev/urandom of=/fixture/probe.bin bs=1M count=4; sync' >/dev/null
expected=$(k -n "$src" exec deploy/fixture -- sha256sum /fixture/probe.bin | cut -d' ' -f1)
original=$(k -n "$src" get pvc fixture -o jsonpath='{.spec.volumeName}')
[[ $original == pvc-* ]]
v apply -f - <<YAML
apiVersion: velero.io/v1
kind: Backup
metadata:
  name: $backup
spec:
  includedNamespaces: [$src]
  excludedResources: [secrets]
  storageLocation: staging-store
  defaultVolumesToFsBackup: true
  snapshotVolumes: false
  ttl: 1h0m0s
YAML
phase(){
  local resource=$1
  for attempt in {1..120}; do
    state=$(v get "$resource" "$backup" -o jsonpath='{.status.phase}')
    case $state in
      Completed) return 0;;
      Failed|PartiallyFailed|FailedValidation|Deleting) v get "$resource" "$backup" -o json|jq '.status'; return 1;;
    esac
    sleep 3
  done
  v get "$resource" "$backup" -o json | jq '.status'
  return 1
}
phase backups.velero.io
v get podvolumebackups.velero.io -l "velero.io/backup-name=$backup" -o json | jq -e '
  .items|length==1 and .[0].status.phase=="Completed" and (.[0].status.snapshotID|length)>0' >/dev/null
echo 'Velero backed up the staging workload and its volume data.'
kubectl delete namespace "$src" --timeout=150s
kubectl wait --for=delete "pv/$original" --timeout=150s
v apply -f - <<YAML
apiVersion: velero.io/v1
kind: Restore
metadata:
  name: $backup
spec:
  backupName: $backup
  namespaceMapping:
    $src: $dst
  restorePVs: true
YAML
phase restores.velero.io
kubectl -n "$dst" rollout status deployment/fixture --timeout=180s
new=$(k -n "$dst" get pvc fixture -o jsonpath='{.spec.volumeName}')
[[ $new == pvc-* && $new != "$original" ]]
v get podvolumerestores.velero.io -l "velero.io/restore-name=$backup" -o json | jq -e '
  .items|length==1 and .[0].status.phase=="Completed"' >/dev/null
actual=$(k -n "$dst" exec deployment/fixture -- sha256sum /fixture/probe.bin | cut -d' ' -f1)
[[ $actual == "$expected" ]]
echo 'Velero restored the deleted app and file into a new namespace and onto a new PV. SHA-256 matched.'
