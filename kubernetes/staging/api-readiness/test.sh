#!/usr/bin/env bash
set -euo pipefail
umask 077
KUBECONFIG="$HOME/.kube/k8s-staging"
export KUBECONFIG
k() { kubectl --request-timeout=8s "$@"; }
[[ $(k config view --minify -o jsonpath='{.clusters[0].cluster.server}') == https://10.42.0.66:6443 ]]
[[ $(k get nodes -o name) == node/talos-staging-01 ]]
d=$(mktemp -d)
id="api-readyz-drill-$$"
cleanup() {
  if [[ -n ${shim:-} ]]; then kill "$shim" 2>/dev/null || true; fi
  docker rm -f "$id" >/dev/null 2>&1 || true
  k delete clusterrolebinding,clusterrole "$id" --ignore-not-found >/dev/null || true
  k -n default delete sa "$id" --ignore-not-found >/dev/null || true
  rm -rf "$d"
}
trap cleanup EXIT
k -n default create sa "$id" >/dev/null
k create clusterrole "$id" --verb=get --non-resource-url=/readyz >/dev/null
k create clusterrolebinding "$id" --clusterrole="$id" --serviceaccount="default:$id" >/dev/null
k -n default create token "$id" --duration=10m > "$d/token"
k config view --raw --flatten --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > "$d/staging-ca.crt"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=staging-drill.invalid \
  -addext subjectAltName=DNS:staging-drill.invalid -keyout "$d/key.pem" -out "$d/cert.pem" >/dev/null 2>&1
cat "$d/staging-ca.crt" "$d/cert.pem" > "$d/ca.pem"
token=$(cat "$d/token")
export DRILL_TOKEN="$token"
sed 's/@TOKEN@/${DRILL_TOKEN}/' "$(dirname "$0")/haproxy.cfg" > "$d/haproxy.cfg"
image=docker.io/library/haproxy@sha256:eafff59d618230cbbfac285637a1d4e8320b44f36d5fafde41926e86b2bb126e
python3 "$(dirname "$0")/shim.py" "$d" &
shim=$!
docker run --rm --network host --user "$(id -u):$(id -g)" --cap-drop ALL -e DRILL_TOKEN -v "$d:/drill:ro" "$image" haproxy -c -f /drill/haproxy.cfg
docker run -d --name "$id" --network host --user "$(id -u):$(id -g)" --cap-drop ALL -e DRILL_TOKEN -v "$d:/drill" "$image" haproxy -f /drill/haproxy.cfg >/dev/null
python3 "$(dirname "$0")/verify.py" "$d"
