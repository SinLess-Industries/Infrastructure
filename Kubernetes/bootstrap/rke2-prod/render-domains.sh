#!/usr/bin/env bash
# Render one manifest from the four domain settings; never export other Secret fields.
set -euo pipefail
context=${KUBE_CONTEXT:?Set KUBE_CONTEXT to the reviewed RKE2 context}
file=${1:?Pass a manifest file}
for key in AEREALITH_DOMAIN ENDLESS_CODEX_DOMAIN SINLESS_GAMES_DOMAIN SINLESS_INDUSTRIES_DOMAIN; do
  value=$(kubectl --context "$context" -n flux-system get secret cluster-secrets -o "jsonpath={.data.$key}" | base64 --decode)
  [[ "$value" =~ ^[a-z0-9][a-z0-9.-]+\.[a-z]+$ ]] || { echo "Invalid or missing domain field: $key" >&2; exit 1; }
  export "$key=$value"
done
# Substitute only these four variables; leave application syntax, e.g. Nginx variables, intact.
python3 - "$file" <<'PY'
import os,re,sys
from pathlib import Path
s=Path(sys.argv[1]).read_text()
print(re.sub(r'\$\{(AEREALITH_DOMAIN|ENDLESS_CODEX_DOMAIN|SINLESS_GAMES_DOMAIN|SINLESS_INDUSTRIES_DOMAIN)\}', lambda m: os.environ[m[1]], s),end="")
PY
