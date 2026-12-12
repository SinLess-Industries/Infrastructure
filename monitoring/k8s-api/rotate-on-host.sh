#!/bin/sh
set -eu
kind=$1
src=$2
case "$kind" in
  proxy) live=/etc/haproxy/k8s-api/probe.pem; service=haproxy; group=root; mode=0600 ;;
  collector) live=/etc/k8s-api-monitor/probe.pem; service=k8s-api-monitor; group=nogroup; mode=0640 ;;
  *) exit 2 ;;
esac
umask 077
backup=$(mktemp)
cp "$live" "$backup"
changed=no
finish() {
  rc=$?
  trap - EXIT
  if [ "$rc" != 0 ] && [ "$changed" = yes ]; then
    install -o root -g "$group" -m "$mode" "$backup" "$live"
    if [ "$kind" = proxy ]; then systemctl reload "$service"; else systemctl restart "$service"; fi
    echo "Rolled back $service credential" >&2
  fi
  rm -f "$backup"
  exit "$rc"
}
trap finish EXIT
openssl x509 -checkend 604800 -noout -in "$src" >/dev/null
cert=$(openssl x509 -in "$src" -noout -pubkey)
key=$(openssl pkey -in "$src" -pubout)
[ "$cert" = "$key" ]
next=$(mktemp "$(dirname "$live")/.probe.XXXXXX")
install -o root -g "$group" -m "$mode" "$src" "$next"
mv -f "$next" "$live"
changed=yes
if [ "$kind" = proxy ]; then
  /usr/sbin/haproxy -c -f /etc/haproxy/haproxy.cfg
  systemctl reload "$service"
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if /usr/local/sbin/k8s-api-lb-health; then break; fi
    sleep 1
  done
  /usr/local/sbin/k8s-api-lb-health
else
  systemctl restart "$service"
  curl -fsS --max-time 8 --retry 4 --retry-connrefused http://127.0.0.1:19643/metrics |
    grep -qx 'homelab_k8s_api_ready{endpoint="shared"} 1'
fi
systemctl is-active "$service"
openssl x509 -in "$live" -noout -enddate
