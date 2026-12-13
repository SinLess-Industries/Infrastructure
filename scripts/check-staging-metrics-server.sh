#!/usr/bin/env bash
set -euo pipefail
k(){ kubectl --kubeconfig "$HOME/.kube/k8s-staging" --context admin@k8s-staging "$@"; }
ns=metrics-server-check
k -n kube-system rollout status deployment/metrics-server --timeout=240s
k wait --for=condition=Available apiservice/v1beta1.metrics.k8s.io --timeout=120s
k -n "$ns" wait --for=condition=Ready pod/resource-probe --timeout=120s
k get apiservice v1beta1.metrics.k8s.io -o json | jq -e '(.spec.insecureSkipTLSVerify // false | not) and ((.spec.caBundle//"")|length>0)' >/dev/null
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for i in {1..45}; do
  if k get --raw "/apis/metrics.k8s.io/v1beta1/namespaces/$ns/pods/resource-probe" >"$tmp/pod" 2>/dev/null &&
     k get --raw '/apis/metrics.k8s.io/v1beta1/nodes' >"$tmp/nodes" 2>/dev/null &&
     k get nodes -o json >"$tmp/expected" &&
     python3 - "$tmp" <<'PY'
import datetime, json, pathlib, re, sys
p=pathlib.Path(sys.argv[1]); now=datetime.datetime.now(datetime.timezone.utc)
def read(file): return json.loads((p/file).read_text())
def valid(m):
    age=(now-datetime.datetime.fromisoformat(m["timestamp"].replace("Z","+00:00"))).total_seconds()
    assert -5 <= age <= 120, age
def usage(m):
    for key in ("cpu","memory"):
        value=m["usage"][key]
        assert re.fullmatch(r"\d+(?:\.\d+)?[a-zA-Z]*",value) and float(re.match(r"\d+(?:\.\d+)?",value)[0])>0, (key,value)
pod=read("pod");valid(pod)
assert pod["metadata"]["name"]=="resource-probe"
for container in pod["containers"]: usage(container)
nodes=read("nodes")["items"]
expected={x["metadata"]["name"] for x in read("expected")["items"] if any(c["type"]=="Ready" and c["status"]=="True" for c in x["status"]["conditions"])}
assert expected and expected <= {x["metadata"]["name"] for x in nodes}, expected
for node in nodes:
    if node["metadata"]["name"] in expected: valid(node);usage(node)
print(f"Fresh CPU and memory metrics for {len(expected)} ready nodes and the test pod.")
PY
  then
    k top nodes
    k -n "$ns" top pod resource-probe --containers
    echo METRICS_SERVER_STAGING_PASS
    exit 0
  fi
  sleep 4
done
exit 1
