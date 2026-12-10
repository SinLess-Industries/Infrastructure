#!/usr/bin/env bash
set -euo pipefail
umask 077
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
for dependency in sops jq; do
  command -v "$dependency" >/dev/null || { printf 'Missing command: %s\n' "$dependency" >&2; exit 1; }
done
list="$(mktemp)"
declare -a sources=() pending=()
cleanup() {
  rm -f -- "$list"
  if (( ${#pending[@]} )); then rm -f -- "${pending[@]}"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
find . -name .git -prune -o -path './.local' -prune -o -type f -name '*.sops.yaml' ! -name '.decrypted~*.sops.yaml' ! -path './.sops.yaml' -print0 > "$list"
skipped=0
while IFS= read -r -d '' file; do
  if ! status="$(sops filestatus "$file" | jq -er 'if (.encrypted | type) == "boolean" then (.encrypted | tostring) else error("invalid SOPS status") end')"; then
    printf 'Could not check %s; no source files replaced.\n' "$file" >&2
    exit 1
  fi
  if [[ "$status" == false ]]; then
    skipped=$((skipped + 1))
    continue
  fi
  tmp="$(mktemp -- "${file%/*}/.sops-decrypt.XXXXXXXX")"
  pending+=("$tmp")
  sources+=("$file")
  if ! sops decrypt "$file" > "$tmp"; then
    printf 'Could not decrypt %s; no source files replaced.\n' "$file" >&2
    exit 1
  fi
done < "$list"
for ((i=0; i<${#sources[@]}; i++)); do
  mv -- "${pending[i]}" "${sources[i]}"
  printf 'Decrypted %s\n' "${sources[i]}"
done
printf 'Decrypted %d in place; skipped %d already plaintext.\n' "${#sources[@]}" "$skipped"
if (( ${#sources[@]} )); then
  echo 'Files now contain plaintext. Run task encrypt before staging or committing.'
fi
