#!/usr/bin/env bash
set -euo pipefail
[[ $# == 3 && $1 =~ ^[a-z-]+$ && $2 =~ ^[a-f0-9]{64}$ && $3 =~ ^(pass|fail)$ ]]
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=4 \
  -o UserKnownHostsFile="$HOME/Projects/Infrastructure/.local/prometheus/known_hosts" \
  debian@10.42.0.251 "sudo -n /usr/bin/python3 /usr/local/lib/k8s-app-health/report-independent.py '$1' '$2' '$3'" </dev/null
