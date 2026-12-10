#!/usr/bin/env bash
set -euo pipefail
umask 077
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

for dependency in sops jq; do
  command -v "$dependency" >/dev/null || { printf 'Missing command: %s\n' "$dependency" >&2; exit 1; }
done

list="$(mktemp)"
pending=''
cleanup() {
  rm -f -- "$list"
  if [[ -n "$pending" ]]; then rm -f -- "$pending"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

find . -name .git -prune -o -path './.local' -prune -o -type f -name '*.sops.yaml' ! -name '.decrypted~*.sops.yaml' ! -path './.sops.yaml' -print0 > "$list"
encrypted=0
skipped=0
while IFS= read -r -d '' file; do
  if ! status="$(sops filestatus "$file" | jq -er 'if (.encrypted | type) == "boolean" then (.encrypted | tostring) else error("invalid SOPS status") end')"; then
    printf 'Could not check %s; left it unchanged.\n' "$file" >&2
    exit 1
  fi
  if [[ "$status" == true ]]; then
    skipped=$((skipped + 1))
    continue
  fi
  pending="$(mktemp -- "${file%/*}/.sops-encrypt.XXXXXXXX")"
  if ! sops encrypt --filename-override "${file#./}" --input-type yaml --output-type yaml "$file" > "$pending" ||
     ! sops filestatus --input-type yaml "$pending" | jq -e '.encrypted == true' >/dev/null ||
     ! awk '/^sops:/{exit} /ENC\[AES256_GCM,/{ found=1 } END { exit !found }' "$pending"; then
    printf 'Encryption failed or no values were encrypted in %s; left it unchanged.\n' "$file" >&2
    exit 1
  fi
  mv -- "$pending" "$file"
  pending=''
  encrypted=$((encrypted + 1))
  printf 'Encrypted %s\n' "$file"
done < "$list"
printf 'Encrypted %d; skipped %d already encrypted.\n' "$encrypted" "$skipped"
