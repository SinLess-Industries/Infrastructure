#!/usr/bin/env bash
set -euo pipefail
ns=valkey-check
k() { kubectl --kubeconfig "$HOME/.kube/k8s-staging" --context admin@k8s-staging -n "$ns" "$@"; }
await_queue() {
  for i in {1..90}; do
    if [[ "$(k exec worker -- valkey-cli -h queue --raw ping 2>/dev/null || true)" == PONG ]]; then return; fi
    sleep 2
  done
  return 1
}
replace_queue() {
  local old new
  old=$(k get pod queue-0 -o jsonpath='{.metadata.uid}')
  k delete pod queue-0 --timeout=120s
  for i in {1..90}; do
    new=$(k get pod queue-0 -o jsonpath='{.metadata.uid}' 2>/dev/null || true)
    [[ -n "$new" && "$new" != "$old" ]] && break
    sleep 2
  done
  [[ -n "$new" && "$new" != "$old" ]]
  k wait --for=condition=Ready pod/queue-0 --timeout=2m
  await_queue
}
q() { k exec worker -- valkey-cli -h queue --raw "$@"; }
k wait --for=condition=Ready pod/worker --timeout=3m
k wait --for=condition=Ready pod/queue-0 --timeout=3m
await_queue
k exec worker -- sh -c 'unset REDISCLI_AUTH; valkey-cli -h queue ping' | grep -F NOAUTH
id="job-$(date +%s)"
claim=$(k get pvc data-queue-0 -o jsonpath='{.metadata.uid}')
[[ "$(q CONFIG GET appendonly | tail -1)" == no ]]
[[ "$(q RPUSH "$id-control" "$id")" == 1 ]]
replace_queue
[[ "$(q LLEN "$id-control")" == 0 ]]
echo 'Control: nonpersistent queue lost its dummy job as expected.'
k patch statefulset queue --type=json \
  -p '[{"op":"replace","path":"/spec/template/spec/containers/0/args/0","value":"exec valkey-server --bind 0.0.0.0 --protected-mode yes --requirepass \"$REDISCLI_AUTH\" --save \"\" --appendonly yes --appendfsync always --dir /data"}]'
k rollout status statefulset/queue --timeout=4m
await_queue
[[ "$(q CONFIG GET appendonly | tail -1)" == yes ]]
[[ "$(q RPUSH "$id-ready" "$id")" == 1 ]]
replace_queue
[[ "$(k get pvc data-queue-0 -o jsonpath='{.metadata.uid}')" == "$claim" ]]
[[ "$(q LINDEX "$id-ready" 0)" == "$id" ]]
# The separate worker claims the job, records completion, and acknowledges it.
k exec worker -- sh -ec '
  q(){ valkey-cli -h queue --raw "$@"; }
  job=$(q BLMOVE "$1-ready" "$1-running" LEFT RIGHT 10)
  test "$job" = "$1"; test "$(q SET "$1-result" "completed:$job" EX 600)" = OK
  test "$(q LREM "$1-running" 1 "$job")" = 1
' -- "$id"
[[ "$(q GET "$id-result")" == "completed:$id" ]]
[[ "$(q LLEN "$id-ready")" == 0 && "$(q LLEN "$id-running")" == 0 ]]
q DEL "$id-result" >/dev/null
echo VALKEY_STAGING_QUEUE_RESTART_PASS
