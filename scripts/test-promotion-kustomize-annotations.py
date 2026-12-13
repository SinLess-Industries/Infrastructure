"""Regression coverage for staging annotation mirroring and production restrictions."""
import importlib.util
import pathlib
import tempfile
import unittest
from unittest.mock import patch

import yaml

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("annotations", HERE / "promotion-kustomize-annotations.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


class PromotionAnnotations(unittest.TestCase):
    def test_all_apps(self):
        for app in mod.APPS:
            with self.subTest(app=app), tempfile.TemporaryDirectory() as directory:
                root = pathlib.Path(directory)
                relative = mod.path_for(app)
                source = root / "source"
                source.mkdir()
                prod = root / relative
                prod.parent.mkdir(parents=True)
                stage = root / "kubernetes/staging/gitops" / app / "kustomization.yaml"
                stage.parent.mkdir(parents=True)
                key = "metadata.sinlessindustries.com/description"
                baseline = {"kind": "Kustomization", "resources": ["prod.yaml"]}
                baseline_stage = {"kind": "Kustomization", "resources": ["stage.yaml"]}
                candidate = {**baseline, "commonAnnotations": {key: app}}
                proposed = yaml.safe_dump(candidate).encode()
                prod.write_text(yaml.safe_dump(baseline))
                stage.write_text(yaml.safe_dump(baseline_stage))
                (source / relative).parent.mkdir(parents=True)
                (source / relative).write_bytes(proposed)
                with patch.object(mod, "APPS", {app: mod.APPS[app]}), patch.object(mod, "path_for", side_effect=[source / relative]):
                    mod.stage(root)
                self.assertEqual(yaml.safe_load(stage.read_text()), {**baseline_stage, "commonAnnotations": {key: app}})
                unsafe = yaml.safe_dump({**candidate, "resources": ["new.yaml"]}).encode()
                with patch.object(mod.subprocess, "check_output", return_value=unsafe):
                    with self.assertRaises(ValueError):
                        mod.promote(app, "test", root)
                self.assertEqual(yaml.safe_load(prod.read_text()), baseline)
                with patch.object(mod.subprocess, "check_output", return_value=proposed):
                    mod.promote(app, "test", root)
                self.assertEqual(prod.read_bytes(), proposed)


if __name__ == "__main__":
    unittest.main()
