#!/usr/bin/env bash
set -euo pipefail
umask 077
if (( $# != 3 )); then
  echo 'Usage: build-offline-kit.sh USB_MOUNT VAULT_SNAPSHOT.age CONSUL_SNAPSHOT.age' >&2
  exit 2
fi
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
target=$(realpath -e -- "$1")
test "$(findmnt -rn -o TARGET --mountpoint "$target")" = "$target" || { echo 'Destination must be an existing drive mountpoint.' >&2; exit 2; }
source=$(findmnt -rn -o SOURCE --mountpoint "$target")
source=${source%%\[*}
test -b "$source" && lsblk -srno TRAN "$source" | grep -Fxq usb || { echo 'Destination must be on an attached USB drive.' >&2; exit 2; }
vault=$(realpath -e -- "$2")
consul=$(realpath -e -- "$3")
test -s "$vault" && test -s "$consul"
identity=${SOPS_AGE_KEY_FILE:-"$HOME/.config/sops/age/keys.txt"}
test -r "$identity"
test "$(findmnt -n -o FSTYPE -T /dev/shm)" = tmpfs
w=$(mktemp -d /dev/shm/homelab-offline-kit.XXXXXXXX)
out="$target/homelab-recovery-$(date -u +%Y%m%dT%H%M%SZ).tar.age"
tmp=$(mktemp -- "$target/.homelab-recovery.XXXXXXXX")
trap 'rm -rf -- "$w"; rm -f -- "$tmp"' EXIT
mkdir "$w/keys" "$w/snapshots" "$w/runbook"
install -m 0600 "$identity" "$w/keys/recovery.agekey"
install -m 0600 "$root/secret-configs/vault-recovery.sops.yaml" "$w/keys/"
install -m 0600 "$root/secret-configs/consul-management.sops.yaml" "$w/keys/"
install -m 0600 "$vault" "$w/snapshots/vault.raft.snap.age"
install -m 0600 "$consul" "$w/snapshots/consul.raft.snap.age"
for n in vault consul; do
  age -d -i "$w/keys/recovery.agekey" "$w/snapshots/$n.raft.snap.age" >/dev/null
  SOPS_AGE_KEY_FILE="$w/keys/recovery.agekey" sops -d "$w/keys/$n-$([ "$n" = vault ] && echo recovery || echo management).sops.yaml" >/dev/null
done
cp "$root"/monitoring/vault-consul/offsite/{offline-kit.md,retention.md,vault-restore-drill.py,consul-restore-drill.py} "$w/runbook/"
cp "$root/monitoring/vault-consul/restore-drill.md" "$w/runbook/"
(cd "$w" && sha256sum snapshots/* > SNAPSHOTS.sha256)
timestamp=$(date -u +%FT%TZ)
printf 'Packaged %s\nTested engine versions: Vault 2.2.2; Consul 2.1.1\n' "$timestamp" > "$w/KIT-INFO.txt"
# Prompts on the local terminal. No password is supplied through an argument or environment variable.
tar -C "$w" -cf - KIT-INFO.txt SNAPSHOTS.sha256 keys snapshots runbook | age -p -o "$tmp"
age -d "$tmp" | tar -tf - > "$w/verify.list"
grep -Fxq keys/recovery.agekey "$w/verify.list"
grep -Fxq snapshots/vault.raft.snap.age "$w/verify.list"
grep -Fxq snapshots/consul.raft.snap.age "$w/verify.list"
test ! -e "$out"
mv -n -- "$tmp" "$out"
test -s "$out"
sync -f "$out"
printf 'Verified encrypted recovery kit: %s\n' "$out"
