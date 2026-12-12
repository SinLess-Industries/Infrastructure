from pathlib import Path
import importlib.util
import unittest

source = Path(__file__).resolve().parents[2] / "ansible/roles/prometheus_collector/files/cloudflare-dns-drift.py"
spec = importlib.util.spec_from_file_location("drift", source)
drift = importlib.util.module_from_spec(spec)
spec.loader.exec_module(drift)

ZONE = "example.com"
BASE = dict(type="TXT", name="example.com", content='"hello"', ttl=300)

class DriftTest(unittest.TestCase):
    def test_same(self):
        self.assertEqual(drift.compare(ZONE, [BASE], [BASE]), ([], 0))

    def test_change_extra_and_missing(self):
        actual = [dict(BASE, ttl=600), dict(BASE, name="extra.example.com")]
        desired = [BASE, dict(BASE, name="missing.example.com")]
        changes, _ = drift.compare(ZONE, desired, actual)
        self.assertEqual({row[2] for row in changes}, {"changed", "extra", "missing"})

    def test_worker_and_acme(self):
        ignored = [dict(BASE, name="_acme-challenge.example.com"),
                   dict(BASE, meta={"read_only": True})]
        self.assertEqual(drift.compare(ZONE, [], ignored), ([], 1))

    def test_empty_zone_and_complex_syntax(self):
        self.assertEqual(drift.parse("# No editable records"), [])
        with self.assertRaises(ValueError):
            drift.parse('resource "cloudflare_dns_record" "foo" {\n  name = local.name\n}')

if __name__ == "__main__":
    unittest.main()
