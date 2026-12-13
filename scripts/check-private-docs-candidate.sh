#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG="$HOME/.kube/k8s-staging"
[[ "$(kubectl config current-context)" == admin@k8s-staging ]]
[[ $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
candidate="main@sha256:$1"
k(){ kubectl --request-timeout=10s "$@"; }
assert_revision(){
  local source sync live
  source=$(k -n flux-system get ocirepository private-docs-candidate -o json)
  sync=$(k -n flux-system get kustomization private-docs-candidate -o json)
  live=$(jq -er '.status.artifact.revision' <<<"$source")
  jq -e --arg rev "$candidate" 'any(.status.conditions[]; .type=="Ready" and .status=="True") and .status.artifact.metadata["org.opencontainers.image.revision"]==$rev' <<<"$source" >/dev/null
  jq -e --arg rev "$live" 'any(.status.conditions[]; .type=="Ready" and .status=="True") and .status.lastAppliedRevision==$rev and .status.observedGeneration==.metadata.generation' <<<"$sync" >/dev/null
}
assert_public_revision(){
  local digest sync
  digest=$(k -n flux-system get ocirepository private-docs-candidate -o jsonpath='{.status.artifact.revision}')
  sync=$(k -n flux-system get kustomization public-docs-candidate -o json)
  jq -e --arg rev "$digest" 'any(.status.conditions[]; .type=="Ready" and .status=="True") and .status.lastAppliedRevision==$rev and .status.observedGeneration==.metadata.generation' <<<"$sync" >/dev/null
}
mode=${DOCS_PROBE_APP:-${PRIVATE_DOCS_ONLY:+private-docs}}
d=$(mktemp -d); chmod 700 "$d"
p=
trap '[[ -z $p ]] || kill "$p" 2>/dev/null || :; rm -rf -- "$d"' EXIT
if [[ "$mode" != public-docs && "$mode" != homepage ]]; then
assert_revision
k -n staging-private-docs rollout status deploy/private-docs --timeout=65s
k -n staging-private-docs port-forward --address 127.0.0.1 service/private-docs :8080 >"$d/forward" 2>&1 & p=$!
port=
for i in {1..15}; do
 port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 8080$/\1/p' "$d/forward" | head -1)
 [[ -z $port ]] || break
 kill -0 "$p"
 sleep 1
done
[[ $port =~ ^[0-9]+$ ]]
for page in index.html site.css operations.html; do
  curl -fsS --max-time 5 "http://127.0.0.1:$port/$page" -o "$d/$page"
  test -s "$d/$page"
done
grep -Fiq 'SinLess Industries Private Docs' "$d/index.html"
if k -n staging-private-docs get deploy private-docs -o json | jq -e '.spec.template.metadata.annotations["private-docs.sinlessindustries.com/release"]|startswith("astro-")' >/dev/null; then
  fetch(){ curl -fsS --max-time 10 "http://127.0.0.1:$port/$1" -o "$d/$2"; }
  fetch diagrams.html diagrams
  fetch pdf-reader.html reader
  fetch pdfs/reader-test.pdf sample.pdf
  fetch diagrams/private-docs-example.drawio example.drawio
  fetch diagrams/private-docs-example.drawio.svg example.svg
  grep -Fq 'language-mermaid' "$d/diagrams"
  grep -Fq '/pdfs/reader-test.pdf' "$d/reader"
  grep -aq '^%PDF-' "$d/sample.pdf"
  grep -Fq '<mxfile' "$d/example.drawio"
  grep -Fq '<svg' "$d/example.svg"
  bundle=$(grep -Eo '/_astro/[A-Za-z0-9._-]+[.]js' "$d/diagrams" | sort -u | sed -n '1p')
  [[ -n $bundle ]]
  fetch "${bundle#/}" bundle.js
  test -s "$d/bundle.js"
  echo 'Private Docs PDF, local Mermaid bundle, and draw.io assets passed.'
fi
if [[ "$mode" == private-docs ]]; then
  assert_revision
  echo "Private Docs passed staging at $candidate"
  exit 0
fi
kill "$p" 2>/dev/null || :
p=
fi
if [[ "$mode" != homepage ]]; then
assert_public_revision
k -n staging-public-docs rollout status deploy/public-docs --timeout=65s
k -n staging-public-docs port-forward --address 127.0.0.1 service/public-docs :8080 >"$d/forward-public" 2>&1 & p=$!
port=
for i in {1..15}; do
 port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 8080$/\1/p' "$d/forward-public" | head -1)
 [[ -z $port ]] || break
 kill -0 "$p"
 sleep 1
done
[[ $port =~ ^[0-9]+$ ]]
curl -fsS --max-time 5 "http://127.0.0.1:$port/" -o "$d/public"
grep -Fq 'Home | SinLess Industries' "$d/public"
asset=$(grep -Eo '/_astro/[a-zA-Z0-9._-]+[.]css' "$d/public" | sort -u | sed -n '1p')
[[ -n $asset ]]
curl -fsS --max-time 5 "http://127.0.0.1:$port$asset" -o "$d/public.css"
test -s "$d/public.css"
if [[ "$mode" == public-docs ]]; then
  assert_public_revision
  exit 0
fi
fi
assert_homepage_revision(){
  local digest sync
  digest=$(k -n flux-system get ocirepository private-docs-candidate -o jsonpath='{.status.artifact.revision}')
  sync=$(k -n flux-system get kustomization homepage-candidate -o json)
  jq -e --arg rev "$digest" 'any(.status.conditions[]; .type=="Ready" and .status=="True") and .status.lastAppliedRevision==$rev and .status.observedGeneration==.metadata.generation' <<<"$sync" >/dev/null
}
assert_homepage_revision
kill "$p" 2>/dev/null || :
p=
k -n staging-homepage rollout status deploy/homepage --timeout=65s
k -n staging-homepage port-forward --address 127.0.0.1 service/homepage :3000 >"$d/forward-homepage" 2>&1 & p=$!
port=
for i in {1..15}; do
 port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 3000$/\1/p' "$d/forward-homepage" | head -1)
 [[ -z $port ]] || break
 kill -0 "$p"; sleep 1
done
[[ $port =~ ^[0-9]+$ ]]
probe(){ curl -fsS --retry 2 --retry-delay 1 --max-time 15 -H 'Host: 127.0.0.1:13000' "http://127.0.0.1:$port/$1"; }
probe api/healthcheck >/dev/null
probe '' >"$d/homepage"
grep -Fq 'SinLess Industries Homelab' "$d/homepage"
probe api/services >"$d/services"
grep -Fq 'PVE-01' "$d/services" || grep -Fiq 'pve-01.local.sinlessindustries.com' "$d/services"
probe images/homepage-background.webp >"$d/background"
test -s "$d/background"
assert_homepage_revision
if [[ "$mode" != homepage ]]; then
  assert_public_revision
  assert_revision
fi
printf 'Docs and Homepage passed staging at %s\n' "$candidate"
