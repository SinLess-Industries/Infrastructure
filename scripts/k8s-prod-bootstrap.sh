#!/usr/bin/env bash
set -euo pipefail
umask 077
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
envdir=terraform/environments/k8s-prod
creds=terraform/credentials
export SSL_CERT_FILE="$PWD/$creds/proxmox-cluster-ca.pem"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
case "${1:-}" in
  bootstrap)
    export TALOS_BOOTSTRAP_PLAN="$scratch/bootstrap.tfplan"
    sops exec-env "$creds/r2-backend.sops.yaml" "sops exec-env $creds/k8s-prod-proxmox.sops.yaml 'bash scripts/k8s-prod-bootstrap.sh plan-and-apply'"
    ;;
  plan-and-apply)
    : "${TALOS_BOOTSTRAP_PLAN:?Run task k8s-prod:bootstrap}"
    terraform -chdir="$envdir" plan -input=false -var-file=production.tfvars -var=stage_vms_only=false -out="$TALOS_BOOTSTRAP_PLAN"
    terraform -chdir="$envdir" show -json "$TALOS_BOOTSTRAP_PLAN" | jq -e '
      all(.resource_changes[]?;
        .change.actions == ["no-op"] or
        (.mode == "data" and .change.actions == ["read"]) or
        (.change.actions == ["create"] and
         (.type | IN("talos_machine_secrets","talos_machine_configuration_apply","talos_machine_bootstrap","talos_cluster_kubeconfig"))))
    ' >/dev/null || { echo "Bootstrap stopped: the plan contains changes outside initial Talos setup." >&2; exit 1; }
    terraform -chdir="$envdir" show -json "$TALOS_BOOTSTRAP_PLAN" |
      jq -er '.variables.nodes.value | to_entries[] | [.key, .value.address] | @tsv' |
      python3 -c 'import concurrent.futures, socket, sys
nodes = [line.rstrip("\n").split("\t") for line in sys.stdin]
def check(node):
    name, address = node
    try:
        with socket.create_connection((address, 50000), timeout=3):
            return None
    except OSError:
        return f"{name} ({address}:50000)"
with concurrent.futures.ThreadPoolExecutor() as pool:
    missing = [node for node in pool.map(check, nodes) if node]
if missing or not nodes:
    sys.exit("Bootstrap stopped: unreachable Talos endpoints: " + ", ".join(missing))
print(f"Talos API port reachable on all {len(nodes)} nodes.")'
    terraform -chdir="$envdir" apply -input=false "$TALOS_BOOTSTRAP_PLAN"
    ;;
  export)
    config="$HOME/.kube/config"
    encrypted=secret-configs/k8s-prod-kubeconfig.sops.yaml
    mkdir -p -- "$HOME/.kube" secret-configs
    if [[ -L "$config" || -L "$encrypted" ]]; then
      echo "Refusing to overwrite a symlink." >&2; exit 1
    fi
    sops exec-env "$creds/r2-backend.sops.yaml" "terraform -chdir=$envdir output -raw kubeconfig" > "$scratch/talos"
    kubectl --kubeconfig "$scratch/talos" config view --raw -o json > "$scratch/new.json"
    jq -e '.clusters | length > 0' "$scratch/new.json" >/dev/null
    if [[ -s "$config" ]]; then
      kubectl --kubeconfig "$config" config view --raw -o json > "$scratch/old.json"
      jq -e -n --slurpfile a "$scratch/old.json" --slurpfile b "$scratch/new.json" '
        all(["clusters","contexts","users"][]; . as $k |
          all($b[0][$k][]?; . as $entry |
            all($a[0][$k][]?; .name != $entry.name or . == $entry)))' >/dev/null ||
        { echo "An existing kubeconfig entry has the same name but different settings; nothing replaced." >&2; exit 1; }
      KUBECONFIG="$config:$scratch/talos" kubectl config view --raw --flatten > "$scratch/merged"
    else
      cp -- "$scratch/talos" "$scratch/merged"
    fi
    sops encrypt --filename-override "$encrypted" --input-type yaml --output-type yaml "$scratch/talos" > "$scratch/sealed"
    sops decrypt --input-type yaml --output-type yaml "$scratch/sealed" >/dev/null
    a=$(mktemp "$HOME/.kube/.config.XXXXXXXX")
    b=$(mktemp secret-configs/.kube-sealed.XXXXXXXX)
    trap 'rm -rf -- "$scratch"; rm -f -- "$a" "$b"' EXIT
    cat "$scratch/merged" > "$a"
    cat "$scratch/sealed" > "$b"
    mv -T -- "$b" "$encrypted"
    mv -T -- "$a" "$config"
    printf 'Saved %s and %s\n' "$encrypted" "$config"
    ;;
  *) echo "Use bootstrap or export." >&2; exit 2 ;;
esac
