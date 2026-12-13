#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
n(){ kubectl -n staging-netbox "$@"; }
verify(){
  local digest
  digest=$(kubectl -n flux-system get ocirepository private-docs-candidate -o json |
    jq -er --arg revision "main@sha256:$1" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$revision)|.status.artifact.revision')
  kubectl -n flux-system get ks netbox-candidate -o json |
    jq -e --arg digest "$digest" '.status.lastAppliedRevision==$digest and .status.observedGeneration==.metadata.generation and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
  for obj in hr/netbox sts/netbox-postgresql sts/netbox-kv deploy/netbox deploy/netbox-worker; do
    n get "$obj" -o json | jq -e '
      .metadata.generation == .status.observedGeneration and
      (if .kind == "HelmRelease" then any(.status.conditions[]; .type=="Ready" and .status=="True")
       else .spec.replicas==1 and .status.readyReplicas==1 end)' >/dev/null
  done
}
db(){ n exec deploy/netbox -c netbox -- /opt/netbox/venv/bin/python /opt/netbox/netbox/manage.py shell -c "$1"; }
pod(){ n get pods -l app.kubernetes.io/instance=netbox,app.kubernetes.io/component=netbox -o json | jq -er '[.items[]|select(.metadata.deletionTimestamp==null)]|.[0].metadata.uid'; }
claim(){ n get pvc storage-netbox-postgresql-0 -o jsonpath='{.metadata.uid}:{.spec.volumeName}'; }
fixture="staging-probe-$(openssl rand -hex 8)"
d=$(mktemp -d); p=
cleanup(){
  [[ -z "$p" ]] || kill "$p" 2>/dev/null || :
  db "from dcim.models import Device, Site, Manufacturer, DeviceType, DeviceRole; Device.objects.filter(name='$fixture').delete(); DeviceType.objects.filter(model='$fixture').delete(); Manufacturer.objects.filter(name='$fixture').delete(); DeviceRole.objects.filter(name='$fixture').delete(); Site.objects.filter(name='$fixture').delete()" >/dev/null 2>&1 || :
  rm -rf "$d"
}
trap cleanup EXIT
verify "$1"
n port-forward --address 127.0.0.1 svc/netbox :80 >"$d/ports" 2>&1 & p=$!
port=
for i in {1..20}; do
  port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> [0-9]*$/\1/p' "$d/ports")
  [[ -z $port ]] || break
  kill -0 "$p"; sleep 1
done
[[ $port =~ ^[0-9]+$ ]]
python3 - "$port" <<'PY'
from http.cookiejar import CookieJar
from pathlib import Path
import sys
from urllib.parse import urlencode
from urllib.request import build_opener, HTTPCookieProcessor, Request
url=f"http://127.0.0.1:{sys.argv[1]}"
client=build_opener(HTTPCookieProcessor(CookieJar()))
login=url+"/login/"
assert client.open(url+"/dcim/devices/", timeout=10).geturl().startswith(login)
with client.open(login, timeout=10) as page:
    import re
    csrf=re.search(r'name="csrfmiddlewaretoken" value="([^"]+)"',page.read().decode()).group(1)
d=Path.home()/"Projects/Infrastructure/.local/staging-netbox"
data=urlencode(dict(username=(d/"user").read_text(),password=(d/"admin").read_text(),csrfmiddlewaretoken=csrf,next="/dcim/devices/")).encode()
assert client.open(Request(login,data,headers={"Referer":login}),timeout=15).geturl().startswith(url+"/dcim/devices/")
PY
uid=$(pod)
volume=$(claim)
[[ $volume == *:staging-netbox-fixture ]]
db "from dcim.models import Device, Site, Manufacturer, DeviceType, DeviceRole; f='$fixture'; s=Site.objects.create(name=f,slug=f); m=Manufacturer.objects.create(name=f,slug=f); t=DeviceType.objects.create(manufacturer=m,model=f,slug=f); r=DeviceRole.objects.create(name=f,slug=f); Device.objects.create(name=f,site=s,device_type=t,role=r)"
n rollout restart deployment/netbox
n rollout status deployment/netbox --timeout=240s
[[ $(pod) != "$uid" && $(claim) == "$volume" ]]
db "from dcim.models import Device; assert Device.objects.filter(name='$fixture',site__slug='$fixture').count()==1"
verify "$1"
echo 'NetBox login, synthetic device creation, and read after app pod replacement passed.'
