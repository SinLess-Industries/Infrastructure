#!/usr/bin/env bash
set -euo pipefail
umask 077
id=metallb-l2-$(date +%s)
net=$id
tmp=$(mktemp -d)
vip=172.29.219.240
image=docker.io/kindest/node:v1.35.0@sha256:4613778f3cfcd10e615029370f5786704559103cf27bef934597ba562b269661
client=docker.io/curlimages/curl@sha256:935d9100e9ba842cdb060de42472c7ca90cfe9a7c96e4dacb55e79e560b3ff40
made=0
export KIND_EXPERIMENTAL_DOCKER_NETWORK=$net KUBECONFIG=$tmp/kubeconfig
cleanup(){ if ((made)); then docker rm -f "$id-client" >/dev/null 2>&1 || true; kind delete cluster --name "$id" >/dev/null 2>&1 || true; docker network rm "$net" >/dev/null 2>&1 || true; fi; rm -rf "$tmp"; }
trap cleanup EXIT
docker network create --driver bridge --subnet 172.29.219.0/24 --ip-range 172.29.219.0/25 "$net"
made=1
cat >"$tmp/kind.yaml" <<'YAML'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
networking:
  apiServerAddress: 127.0.0.1
nodes:
  - role: control-plane
    kubeadmConfigPatches:
      - |
        kind: InitConfiguration
        timeouts:
          controlPlaneComponentHealthCheck: 10m0s
  - role: worker
  - role: worker
YAML
kind create cluster --name "$id" --image "$image" --config "$tmp/kind.yaml" --kubeconfig "$KUBECONFIG" --wait 6m
[[ $(kubectl config current-context) == "kind-$id" ]]
for node in "$id-control-plane" "$id-worker" "$id-worker2"; do
  docker inspect "$node" | jq -e --arg net "$net" '.[0].NetworkSettings.Networks | keys == [$net]' >/dev/null
done
helm --kubeconfig "$KUBECONFIG" install metallb metallb --repo https://metallb.github.io/metallb --version 0.16.2 --namespace metallb-system --create-namespace --set frrk8s.enabled=false --set speaker.frr.enabled=false --wait --timeout 10m
kubectl label node "$id-worker" "$id-worker2" fixture.metallb.io/worker=true
cat <<YAML | kubectl apply -f -
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata: {name: fixture, namespace: metallb-system}
spec:
  addresses: [$vip/32]
  autoAssign: false
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata: {name: fixture, namespace: metallb-system}
spec:
  ipAddressPools: [fixture]
  nodeSelectors:
    - matchLabels: {fixture.metallb.io/worker: "true"}
---
apiVersion: apps/v1
kind: DaemonSet
metadata: {name: fixture}
spec:
  selector: {matchLabels: {app: fixture}}
  template:
    metadata: {labels: {app: fixture}}
    spec:
      nodeSelector: {fixture.metallb.io/worker: "true"}
      containers:
      - name: web
        image: docker.io/nginxinc/nginx-unprivileged@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03
        readinessProbe: {httpGet: {path: /, port: 8080}}
---
apiVersion: v1
kind: Service
metadata:
  name: fixture
  annotations: {metallb.io/address-pool: fixture}
spec:
  type: LoadBalancer
  externalTrafficPolicy: Local
  selector: {app: fixture}
  ports: [{port: 80, targetPort: 8080}]
YAML
kubectl rollout status ds/fixture --timeout=300s
kubectl wait --for="jsonpath={.status.loadBalancer.ingress[0].ip}=$vip" svc/fixture --timeout=90s
docker run -d --name "$id-client" --network "$net" --entrypoint /bin/sh "$client" -c 'sleep 240'
probe(){ docker exec "$id-client" curl --noproxy '*' -fsS --connect-timeout 1 --max-time 2 "http://$vip/" | grep -q 'Welcome to nginx'; }
arp(){ docker exec "$id-client" cat /proc/net/arp | awk -v ip="$vip" '$1==ip && $3=="0x2"{print $4}'; }
for n in {1..30}; do if probe; then break; fi; [[ $n != 30 ]]; sleep 2; done
oldmac=$(arp)
[[ -n $oldmac ]]
owner=
for node in "$id-worker" "$id-worker2"; do
  mac=$(docker inspect "$node" |jq -er --arg n "$net" '.[0].NetworkSettings.Networks[$n].MacAddress')
  if [[ $mac == "$oldmac" ]]; then owner=$node; fi
done
[[ -n $owner ]]
echo "VIP works over HTTP and is advertised by $owner ($oldmac)."
began=$(date +%s)
docker network disconnect "$net" "$owner"
[[ $(docker inspect "$owner" | jq -r --arg n "$net" '.[0].NetworkSettings.Networks | has($n)') == false ]]
fails=0
for i in {1..70}; do
  if probe && [[ -n $(arp) && $(arp) != "$oldmac" ]]; then
    echo "VIP recovered after $(( $(date +%s) - began )) seconds; $fails failed probes; MAC $(arp)."
    [[ $(kubectl get svc fixture -o jsonpath='{.status.loadBalancer.ingress[0].ip}') == "$vip" ]]
    echo METALLB_L2_ADVERTISER_FAILOVER_PASS
    exit 0
  fi
  fails=$((fails+1)); sleep 1
done
exit 1
