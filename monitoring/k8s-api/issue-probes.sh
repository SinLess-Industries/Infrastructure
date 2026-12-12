#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ $# == 1 ]] || { echo "Usage: $0 /private/material-directory"; exit 1; }
w=$1
k() { kubectl --context admin@k8s-prod --request-timeout=8s "$@"; }
[[ $(k config view --minify -o jsonpath='{.clusters[0].cluster.server}') =~ ^https://10\.42\.0\.(246|5):6443$ ]]
[[ $(k get node talos-prod-cp-03 -o name) == node/talos-prod-cp-03 ]]
k apply -f "$(dirname "$0")/probe-rbac.yaml"
for i in 01 02; do
 d="$w/api-lb-$i"; mkdir -p "$d"
 name="homelab-api-monitor-probe-$i"
 csr="$name-$(date -u +%Y%m%d%H%M%S)"
 openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj "/CN=$name" -keyout "$d/key.pem" -out "$d/probe.csr" 2>/dev/null
 jq -n --arg name "$csr" --arg request "$(base64 -w0 "$d/probe.csr")" '{apiVersion:"certificates.k8s.io/v1",kind:"CertificateSigningRequest",metadata:{name:$name},spec:{request:$request,signerName:"kubernetes.io/kube-apiserver-client",expirationSeconds:2592000,usages:["digital signature","client auth"]}}' | k create -f -
 k certificate approve "$csr"
 for count in $(seq 1 12); do k get csr "$csr" -o jsonpath='{.status.certificate}'|base64 -d >"$d/crt.pem"; test ! -s "$d/crt.pem" || break; sleep 1; done
 openssl x509 -in "$d/crt.pem" -noout -subject -enddate
 k config view --raw --flatten --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}'|base64 -d >"$d/ca.crt"
 cat "$d/crt.pem" "$d/key.pem" >"$d/probe.pem"
 for n in 240 241 242; do curl -fsS --max-time 5 --cacert "$d/ca.crt" --cert "$d/probe.pem" "https://10.42.0.$n:6443/readyz"|grep -qx ok; done
 [[ $(curl -sS --max-time 5 --cacert "$d/ca.crt" --cert "$d/probe.pem" -o /dev/null -w '%{http_code}' https://10.42.0.241:6443/api/v1/nodes) == 403 ]]
done
