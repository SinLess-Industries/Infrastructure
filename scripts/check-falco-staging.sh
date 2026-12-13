#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
testns=staging-falco-test
falcons=staging-falco
kubectl -n "$falcons" wait --for=condition=Ready helmrelease/falco --timeout=300s
kubectl -n "$falcons" rollout status daemonset/falco --timeout=180s
id=$(openssl rand -hex 4)
positive=falco-shell-$id
control=falco-normal-$id
start=$(date -u +%Y-%m-%dT%H:%M:%SZ)
tmp=$(mktemp -d)
trap 'kubectl -n "$testns" delete pod "$positive" "$control" --ignore-not-found --wait=false >/dev/null || :; rm -rf "$tmp"' EXIT
for name in "$positive" "$control"; do
  kubectl -n "$testns" apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: $name
spec:
  automountServiceAccountToken: false
  nodeSelector: {kubernetes.io/hostname: talos-staging-worker-01}
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    seccompProfile: {type: RuntimeDefault}
  containers:
  - name: probe
    image: docker.io/library/busybox:1.37.0
    command: [sleep, "240"]
    resources:
      requests: {cpu: 10m, memory: 8Mi}
      limits: {memory: 32Mi}
    securityContext:
      allowPrivilegeEscalation: false
      capabilities: {drop: [ALL]}
YAML
done
kubectl -n "$testns" wait --for=condition=Ready pod/"$positive" pod/"$control" --timeout=90s
falco=$(kubectl -n "$falcons" get pod -l app.kubernetes.io/name=falco --field-selector spec.nodeName=talos-staging-worker-01 -o json | jq -er '.items[]|select(.status.phase=="Running" and .metadata.deletionTimestamp==null)|.metadata.name' | head -1)
kubectl -n "$testns" exec "$control" -- /bin/echo normal-workload
printf 'echo staging-shell-test; exit\n' | script -q -e -c "kubectl -n $testns exec -it $positive -- /bin/sh" /dev/null >"$tmp/terminal"
grep -q staging-shell-test "$tmp/terminal"
for i in {1..25}; do
  kubectl -n "$falcons" logs "$falco" -c falco --since-time="$start" >"$tmp/log"
  jq -Rc 'fromjson? | select(.rule=="Terminal shell in container")' "$tmp/log" >"$tmp/events"
  if jq -es --arg pod "$positive" --arg ns "$testns" '
    any(.[]; .output_fields["k8s.pod.name"]==$pod and .output_fields["k8s.ns.name"]==$ns)
  ' "$tmp/events" >/dev/null; then
    jq -es --arg pod "$control" 'all(.[]; .output_fields["k8s.pod.name"]!=$pod)' "$tmp/events" >/dev/null
    printf 'Falco detected the terminal shell in %s/%s; no shell alert for %s.\n' "$testns" "$positive" "$control"
    exit 0
  fi
  sleep 3
done
grep -E 'Terminal shell in container' "$tmp/log" | tail -5 >&2 || :
echo 'No attributed Falco shell event received.' >&2
exit 1
