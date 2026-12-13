#!/usr/bin/env bash
set -euo pipefail
ns=netbox-queue-check
k(){ kubectl --context admin@k8s-staging --kubeconfig "$HOME/.kube/k8s-staging" -n "$ns" "$@"; }
manage(){ k exec netbox-runner -- /opt/netbox/venv/bin/python /opt/netbox/netbox/manage.py "$@"; }
q(){ k exec queue-client -- valkey-cli -h queue --raw "$@"; }
k rollout status deploy/postgres --timeout=240s
k rollout status sts/queue --timeout=240s
k wait --for=condition=Ready pod/netbox-runner pod/queue-client --timeout=240s
manage migrate --noinput
[[ "$(q CONFIG GET appendonly | tail -1)" == yes ]]
id=$(manage shell -c 'from core.jobs import SystemHousekeepingJob; import uuid; j=SystemHousekeepingJob.enqueue(name="queue-restart-"+uuid.uuid4().hex, queue_name="default"); j.refresh_from_db(); assert j.status == "pending", j.status; assert j._is_rq_job_present(), j.job_id; print(j.job_id)' | grep -Ex '[0-9a-f-]{36}' | tail -1)
[[ "$id" =~ ^[0-9a-f-]{36}$ ]]
echo "NetBox job pending before replacement: $id"
claim=$(k get pvc data-queue-0 -o jsonpath='{.metadata.uid}:{.spec.volumeName}')
old=$(k get pod queue-0 -o jsonpath='{.metadata.uid}')
k delete pod queue-0 --timeout=180s
for i in {1..90}; do
  new=$(k get pod queue-0 -o jsonpath='{.metadata.uid}' 2>/dev/null || true)
  [[ -n "$new" && "$new" != "$old" ]] && break
  sleep 2
done
[[ -n "$new" && "$new" != "$old" ]]
k wait --for=condition=Ready pod/queue-0 --timeout=180s
[[ "$(k get pvc data-queue-0 -o jsonpath='{.metadata.uid}:{.spec.volumeName}')" == "$claim" ]]
for i in {1..30}; do [[ "$(q PING 2>/dev/null || true)" == PONG ]] && break; sleep 1; done
manage shell -c "from core.models import Job; j=Job.objects.get(job_id='$id'); assert j.status == 'pending' and j._is_rq_job_present(), j.status; print('The same NetBox job is still queued after replacement.')"
manage rqworker --burst default
manage shell -c "from core.models import Job; j=Job.objects.get(job_id='$id'); print('NetBox job final status:',j.status,'started:',j.started,'completed:',j.completed,'error:',j.error); assert j.status == 'completed' and j.started and j.completed, (j.status,j.error)"
echo NETBOX_STAGING_JOB_SURVIVED_QUEUE_RESTART
