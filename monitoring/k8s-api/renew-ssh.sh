#!/usr/bin/env bash
set -euo pipefail
umask 077
base="$HOME/Projects/Infrastructure/.local"
p=$(cd "$(dirname "$0")" && pwd)
mode=${1:-renew}
[[ "$mode" == check || "$mode" == renew || "$mode" == force ]]
only=${2:-}
k(){ kubectl --kubeconfig "$HOME/.kube/config" --context admin@k8s-prod-ha --request-timeout=10s "$@"; }
[[ $(k config view --minify -o jsonpath='{.clusters[0].cluster.server}') == https://10.42.0.5:6443 ]]
[[ $(k get --raw=/readyz) == ok ]]
exec 9>"$base/k8s-api-lb/renew.lock"
flock -n 9
ssh_host() {
  ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=5 -o UserKnownHostsFile="$base/$known" "$host" "$@"
}
probe_host() {
  [[ $(k --server="https://$1:6443" --tls-server-name=kubernetes get --raw=/readyz) == ok ]]
}
for role in proxy-01 proxy-02 collector-01; do
  [[ -z "$only" || "$only" == "$role" ]] || continue
  case "$role" in
    proxy-01) host=dnsadmin@10.42.0.253; known=lan-dns/known_hosts; cn=homelab-api-lb-probe-01; other=10.42.0.254 ;;
    proxy-02) host=dnsadmin@10.42.0.254; known=lan-dns/known_hosts; cn=homelab-api-lb-probe-02; other=10.42.0.253 ;;
    collector-01) host=debian@10.42.0.251; known=prometheus/known_hosts; cn=homelab-api-monitor-probe-01 ;;
  esac
  kind=${role%-0?}
  if [[ "$kind" == proxy ]]; then live=/etc/haproxy/k8s-api/probe.pem; else live=/etc/k8s-api-monitor/probe.pem; fi
  end=$(ssh_host "sudo -n openssl x509 -in '$live' -noout -enddate" </dev/null)
  echo "$role $end"
  if [[ "$mode" != force ]] && (( $(date -d "${end#notAfter=}" +%s) - $(date +%s) > 604800 )); then continue; fi
  [[ "$mode" != check ]] || continue
  if [[ "$kind" == proxy ]]; then probe_host "$other"; fi
  d=$(mktemp -d)
  trap 'rm -rf "$d"' EXIT
  openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj "/CN=$cn" -keyout "$d/key" -out "$d/csr" 2>/dev/null
  name="$cn-$(date -u +%Y%m%d%H%M%S)"
  jq -n --arg name "$name" --arg request "$(base64 -w0 "$d/csr")" '{apiVersion:"certificates.k8s.io/v1",kind:"CertificateSigningRequest",metadata:{name:$name},spec:{request:$request,signerName:"kubernetes.io/kube-apiserver-client",expirationSeconds:2592000,usages:["digital signature","client auth"]}}' | k create -f -
  k certificate approve "$name"
  for ((i=0;i<15;i++)); do
    k get csr "$name" -o jsonpath='{.status.certificate}' | base64 -d > "$d/cert"
    [[ ! -s "$d/cert" ]] || break
    sleep 1
  done
  openssl x509 -in "$d/cert" -noout -checkend 2419200
  cat "$d/cert" "$d/key" > "$d/probe.pem"
  k config view --minify --raw --flatten -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d >"$d/ca"
  for n in 240 241 242; do
    curl -fsS --max-time 6 --cacert "$d/ca" --cert "$d/probe.pem" "https://10.42.0.$n:6443/readyz" | grep -qx ok
  done
  cp "$p/rotate-on-host.sh" "$d/"
  tar -C "$d" -cf - probe.pem rotate-on-host.sh | ssh_host "set -eu; umask 077; d=\$(mktemp -d); trap 'rm -rf \"\$d\"' EXIT; tar -xf - -C \"\$d\"; sudo -n sh \"\$d/rotate-on-host.sh\" '$kind' \"\$d/probe.pem\""
  k delete csr "$name"
  if [[ "$kind" == proxy ]]; then probe_host "${host#*@}"; fi
  [[ $(k get --raw=/readyz) == ok ]]
  rm -rf "$d"
  trap - EXIT
done
