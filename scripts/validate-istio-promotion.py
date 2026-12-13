"""Limit Istio promotion to rendered descriptive edits on the staging-tested chart."""
import pathlib
import sys
import subprocess
import yaml

live, candidate = map(pathlib.Path, sys.argv[1:])

def rendered(path, name, app):
    for entry in path.rglob("*"):
        assert not entry.is_symlink()
        assert entry.is_dir() or entry.suffix in {".yaml", ".yml", ".json", ".md"}
    values = [d for d in yaml.safe_load_all(subprocess.check_output(["kubectl", "kustomize", str(path)])) if d]
    assert len(values) == 2
    (doc,) = [d for d in values if d['kind'] == 'HelmRelease']
    (repo,) = [d for d in values if d['kind'] == 'HelmRepository']
    assert repo['metadata']['name'] == name and repo['metadata']['namespace'] == 'networking'
    assert (doc["kind"], doc["metadata"]["namespace"], doc["metadata"]["name"]) == ("HelmRelease", "networking", name)
    assert doc["spec"]["chart"]["spec"]["chart"] == app
    assert doc["spec"]["chart"]["spec"]["version"] == "1.32.1"
    for metadata in (doc["metadata"], doc["spec"].get("commonMetadata", {})):
        annotations = metadata.get("annotations", {})
        for key in ("metadata.sinlessindustries.com/description", "metadata.sinlessindustries.com/source"):
            if key in annotations:
                value = annotations.pop(key)
                assert isinstance(value, str) and len(value) <= 1024
        if not annotations:
            metadata.pop("annotations", None)
    if not doc["spec"].get("commonMetadata"):
        doc["spec"].pop("commonMetadata", None)
    return doc, repo

for name, chart in (("istio-base", "base"), ("istiod", "istiod")):
    assert rendered(live / name, name, chart) == rendered(candidate / name, name, chart), f"{name}: untested Istio runtime change"
