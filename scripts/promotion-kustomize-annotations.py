#!/usr/bin/env python3
"""Mirror descriptive Kustomize annotations without importing production resources."""
import pathlib
import subprocess
import sys

import yaml

APPS = dict(
    private_docs="management", homepage="management", qdrant="data",
    opencost="monitoring", nats="data", netbox="management",
    semaphore="automation", longhorn="data", kiali="monitoring",
    keda="automation", falco="security", velero="data",
    external_secrets="security", cert_manager="security",
)
APPS = {name.replace("_", "-"): namespace for name, namespace in APPS.items()}
FIELDS = {
    "metadata.sinlessindustries.com/description",
    "metadata.sinlessindustries.com/source",
}


def parse(data):
    value = yaml.safe_load(data)
    if not isinstance(value, dict) or value.get("kind") != "Kustomization":
        raise ValueError("Expected a Kustomization")
    return value


def selected(doc):
    values = doc.get("commonAnnotations", {})
    if not isinstance(values, dict):
        raise ValueError("commonAnnotations must be a map")
    result = {key: value for key, value in values.items() if key in FIELDS}
    if any(not isinstance(x, str) or len(x) > 1024 for x in result.values()):
        raise ValueError("Descriptive annotations must be short strings")
    return result


def structural(doc):
    result = dict(doc)
    rest = {k: v for k, v in result.pop("commonAnnotations", {}).items() if k not in FIELDS}
    if rest:
        result["commonAnnotations"] = rest
    return result


def path_for(app):
    return pathlib.Path("kubernetes/apps", APPS[app], app, "kustomization.yaml")


def stage(bundle):
    for app in APPS:
        try:
            annotations = selected(parse(path_for(app).read_text()))
        except (ValueError, OSError, yaml.YAMLError) as exc:
            print(f"{app}: cannot mirror descriptive annotations: {exc}", file=sys.stderr)
            continue  # Preserve independent staging for all other apps.
        path = bundle / "kubernetes/staging/gitops" / app / "kustomization.yaml"
        doc = parse(path.read_text())
        existing = doc.setdefault("commonAnnotations", {})
        for key in FIELDS:
            existing.pop(key, None)
        existing.update(annotations)
        if not existing:
            doc.pop("commonAnnotations", None)
        path.write_text(yaml.safe_dump(doc, sort_keys=False))


def promote(app, candidate, live):
    if app not in APPS:
        return
    path = path_for(app)
    proposed = subprocess.check_output(["git", "show", f"{candidate}:{path}"])
    dest = live / path
    previous, change = parse(dest.read_bytes()), parse(proposed)
    if structural(previous) != structural(change):
        raise ValueError(f"{app}: non-descriptive Kustomize change requires dedicated staging coverage")
    selected(change)
    dest.write_bytes(proposed)


if __name__ == "__main__":
    mode, *args = sys.argv[1:]
    if mode == "stage":
        stage(pathlib.Path(args[0]))
    elif mode == "promote":
        promote(args[0], args[1], pathlib.Path(args[2]))
    else:
        raise SystemExit("Expected stage or promote")
