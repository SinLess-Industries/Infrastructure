#!/usr/bin/env bash
set -euo pipefail
[[ $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
base="$HOME/Projects/Infrastructure/.local/prometheus/known_hosts"
root=$(cd "$(dirname "$0")/../.." && pwd)
rc=0
"$root/scripts/check-private-docs-candidate.sh" "$1" || rc=$?
if (( rc == 0 )) && [[ ${REQUIRE_QDRANT:-false} == true ]]; then
  "$root/scripts/check-qdrant-candidate.sh" "$1" || rc=$?
fi
if (( rc == 0 )) && [[ ${REQUIRE_OPENCOST:-false} == true ]]; then
  "$root/scripts/check-opencost-candidate.sh" "$1" || rc=$?
fi
if (( rc == 0 )) && [[ ${REQUIRE_NATS:-false} == true ]]; then
  "$root/scripts/check-nats-candidate.sh" "$1" || rc=$?
fi
if (( rc == 0 )) && [[ ${REQUIRE_NETBOX:-false} == true ]]; then
  "$root/scripts/check-netbox-candidate.sh" "$1" || rc=$?
fi
if (( rc == 0 )) && [[ ${REQUIRE_SEMAPHORE:-false} == true ]]; then
  "$root/scripts/check-semaphore-candidate.sh" "$1" || rc=$?
fi
result=pass
(( rc == 0 )) || result=fail
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$base" \
  debian@10.42.0.251 "sudo -n /usr/bin/python3 /usr/local/lib/k8s-app-health/report-release.py '$1' '$result'" </dev/null
exit "$rc"
