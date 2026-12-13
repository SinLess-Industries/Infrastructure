#!/usr/bin/env python3
"""Approve only exact serving identities for the four known staging nodes."""
import base64, json, os, re, subprocess
expected={
    "talos-staging-01":"10.42.0.66",
    "talos-staging-worker-01":"10.42.0.67",
    "talos-staging-cp-02":"10.42.0.70",
    "talos-staging-cp-03":"10.42.0.71",
}
k=["kubectl","--kubeconfig",os.path.expanduser("~/.kube/k8s-staging"),"--context","admin@k8s-staging"]
def get(resource):
    return json.loads(subprocess.check_output(k+["get",resource,"-o","json"]))["items"]
inventory={n["metadata"]["name"]:n for n in get("nodes")}
for c in get("csr"):
    spec=c["spec"]
    if spec["signerName"]!="kubernetes.io/kubelet-serving" or c.get("status",{}).get("conditions"): continue
    username=spec["username"]
    host=username.removeprefix("system:node:")
    if host not in expected or username!=f"system:node:{host}": continue
    ip=expected[host]
    assert {a["address"] for a in inventory[host]["status"]["addresses"] if a["type"]=="InternalIP"}=={ip}
    assert "system:nodes" in spec["groups"]
    assert set(spec["usages"]) in ({"digital signature","server auth"},{"digital signature","key encipherment","server auth"})
    out=subprocess.check_output(["openssl","req","-inform","PEM","-verify","-noout","-subject","-nameopt","RFC2253","-text"],input=base64.b64decode(spec["request"])).decode()
    assert "subject=CN=system:node:"+host+",O=system:nodes" in out.splitlines()
    san=re.search(r"Subject Alternative Name:\s*\n\s*([^\n]+)",out)
    assert san and {s.strip() for s in san[1].split(",")}=={f"DNS:{host}",f"IP Address:{ip}"}
    subprocess.run(k+["certificate","approve",c["metadata"]["name"]],check=True)
