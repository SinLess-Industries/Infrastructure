#!/usr/bin/env bash
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
mode="${1:-}"
target="${2:-}"
case "$mode" in --validate|--build) ;; *) echo "Usage: $0 --validate|--build all|NODE" >&2; exit 2;; esac
case "$target" in all|pve-01|pve-03|pve-04) ;; *) echo "Choose all, pve-01, pve-03, or pve-04." >&2; exit 2;; esac
packer="${PACKER_BIN:-packer}"
command -v "$packer" >/dev/null
if [[ "$mode" == "--build" ]]; then
  : "${PKR_VAR_api_token_id:?Set the dedicated Packer API token ID.}"
  : "${PKR_VAR_api_token_secret:?Set the dedicated Packer API token secret.}"
  : "${PACKER_HTTP_ADDRESS:?Set the controller address reachable from vmbr0.}"
fi
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
umask 077
ssh-keygen -q -t ed25519 -N '' -C packer-build-only -f "$work/build_key"
mkdir "$work/http"
python3 - "$here/preseed.cfg.in" "$work/build_key.pub" "$work/http/preseed.cfg" <<'PY'
import pathlib, secrets, subprocess, sys
template, key, dest = map(pathlib.Path,sys.argv[1:])
pub=key.read_text().strip()
assert pub.startswith("ssh-ed25519 ") and "'" not in pub and "\n" not in pub
h=subprocess.check_output(["openssl","passwd","-6","-stdin"],input=(secrets.token_hex(32)+"\n").encode()).decode().strip()
assert h.startswith("$6$")
dest.write_text(template.read_text().replace("@PUBLIC_KEY@",pub).replace("@PASSWORD_HASH@",h))
PY
export PKR_VAR_seed_directory="$work/http"
export PKR_VAR_ssh_private_key_file="$work/build_key"
export PKR_VAR_http_ip="${PACKER_HTTP_ADDRESS:-127.0.0.1}"
if [[ "$mode" == "--validate" ]]; then
  export PKR_VAR_api_token_id=unused@pve\!validate PKR_VAR_api_token_secret=validation-placeholder
fi
"$packer" init "$here/template.pkr.hcl"
while IFS=$'\t' read -r node vmid storage hostname; do
  [[ "$target" == all || "$node" == "$target" ]] || continue
  export PKR_VAR_node="$node" PKR_VAR_vm_id="$vmid" PKR_VAR_vm_storage="$storage"
  export PKR_VAR_endpoint="https://$hostname:8006/api2/json"
  printf 'Debian 13 target: %s, VM %s, storage %s\n' "$node" "$vmid" "$storage"
  "$packer" validate "$here/template.pkr.hcl"
  if [[ "$mode" == "--build" ]]; then
    # Refuse a VM ID collision before building. Any API failure is a hard stop.
    python3 - <<'PY'
import json,os,ssl,urllib.request
endpoint=os.environ["PKR_VAR_endpoint"]
token=os.environ["PKR_VAR_api_token_id"]+"="+os.environ["PKR_VAR_api_token_secret"]
req=urllib.request.Request(endpoint+"/cluster/resources?type=vm",headers={"Authorization":"PVEAPIToken="+token})
with urllib.request.urlopen(req,context=ssl.create_default_context(),timeout=10) as r:
    resources=json.load(r)["data"]
vmid=int(os.environ["PKR_VAR_vm_id"])
name="debian-13-template-"+os.environ["PKR_VAR_node"]
if any(row.get("vmid")==vmid or row.get("name")==name for row in resources):
    raise SystemExit("VM ID or template name is already occupied; nothing overwritten.")
PY
    "$packer" build -on-error=cleanup "$here/template.pkr.hcl"
  fi
done < "$here/nodes.tsv"
