#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
cd "$(dirname "$0")/.."
d=$HOME/Projects/Infrastructure/.local/private-docs-gate
umask 077
exec 9>"$d/cloudflared.lock"
flock -n 9 || exit 0
git fetch --quiet --no-tags origin refs/heads/main
rev=$(git rev-parse FETCH_HEAD)
path=kubernetes/apps/networking/cloudflared
fingerprint=$(git rev-parse "$rev:$path")
[[ $(cat "$d/cloudflared-promoted" 2>/dev/null || true) != "$fingerprint" ]] || exit 0
[[ $(cat "$d/cloudflared-rejected" 2>/dev/null || true) != "$rev" ]] || exit 0
if ! bash scripts/check-cloudflared-candidate.sh "$rev"; then
  printf '%s\n' "$rev" > "$d/cloudflared-rejected"
  exit 1
fi
[[ $(git ls-remote origin refs/heads/main | cut -f1) == "$rev" ]] || exit 75
decision=$(mktemp); trap 'rm -f "$decision"' EXIT
printf 'app-scope/v1/cloudflared:%s' "$rev" >"$decision"
sig=$(openssl pkeyutl -sign -rawin -inkey "$d/signing.key" -in "$decision" | base64 -w0)
url=$(gh workflow run promote-private-docs.yaml --repo SinLess-Industries/Infrastructure --ref main -f app=cloudflared -f "candidate=$rev" -f "signature=$sig")
[[ $url =~ /actions/runs/([0-9]+)$ ]]
gh run watch "${BASH_REMATCH[1]}" --repo SinLess-Industries/Infrastructure --exit-status --interval 5
printf '%s\n' "$fingerprint" > "$d/cloudflared-promoted"
rm -f "$d/cloudflared-rejected"
