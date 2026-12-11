#!/usr/bin/env bash
set -euo pipefail
umask 077
out=../../../.local/lan-dns
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$USER_DATA" > "$tmp/user-data"
printf 'instance-id: %s-v1\nlocal-hostname: %s\n' "$VM_NAME" "$VM_NAME" > "$tmp/meta-data"
printf 'version: 2\nethernets:\n  lan:\n    match: {macaddress: "%s"}\n    set-name: lan0\n    addresses: ["%s/24"]\n    routes: [{to: default, via: 10.42.0.1}]\n    nameservers: {addresses: [10.42.0.1]}\n' "$VM_MAC" "$VM_IP" > "$tmp/network-config"
mkisofs -quiet -volid cidata -joliet -rock -o "$out/$VM_NAME-seed.iso" "$tmp"
