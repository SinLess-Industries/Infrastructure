"""Keep tunnel promotion scoped to the tested connector and its CA mount."""
import pathlib
import subprocess
import sys

import yaml

live, candidate = map(pathlib.Path, sys.argv[1:])
for entry in candidate.rglob("*"):
    assert not entry.is_symlink()
    assert entry.is_dir() or entry.suffix in {".yaml", ".yml", ".json", ".md"}
def rendered(path):
    result = subprocess.check_output(["kubectl", "kustomize", str(path)])
    docs = [d for d in yaml.safe_load_all(result) if d]
    assert len(docs) == 1
    doc, = docs
    assert (doc["kind"], doc["metadata"]["namespace"], doc["metadata"]["name"]) == (
        "Deployment", "networking", "cloudflared-public-docs")
    return doc

before, after = rendered(live), rendered(candidate)
def remove_scoped_fields(doc, required):
    doc["metadata"].get("annotations", {}).pop("metadata.sinlessindustries.com/description", None)
    pod = doc["spec"]["template"]["spec"]
    assert len(pod["containers"]) == 1
    c, = pod["containers"]
    for parent, field, exact in (
        (pod, "volumes", {"name": "unifi-origin-ca", "configMap": {"name": "unifi-ca"}}),
        (c, "volumeMounts", {"name": "unifi-origin-ca", "mountPath": "/etc/cloudflared/unifi-origin", "readOnly": True}),
    ):
        old = parent.pop(field, [])
        if required:
            assert old.count(exact) == 1, f"Missing required {field}"
        rest = [item for item in old if item != exact]
        if rest:
            parent[field] = rest
remove_scoped_fields(before, False)
remove_scoped_fields(after, True)
assert before == after, "Candidate differs beyond reviewed CA mount and description"
