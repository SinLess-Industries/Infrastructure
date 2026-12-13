import argparse
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import initialize as init


class Response:
    def __init__(self, body): self.body = body
    def __enter__(self): return self
    def __exit__(self, *args): pass
    def read(self): return json.dumps(self.body).encode()


class InitializeTests(unittest.TestCase):
    def test_fresh_vault_archives_and_overwrites_only_after_credential_checks(self):
        for accept in (True, False):
            with tempfile.TemporaryDirectory() as name:
                root = Path(name) / "checkout"
                (root / "secret-configs").mkdir(parents=True)
                archive = Path(name) / "offline"
                archive.mkdir(mode=0o700)
                target = root / "secret-configs" / init.FILES["vault"]
                target.write_text("mock-old-ciphertext")
                host = "fresh-a.example.invalid"
                args = argparse.Namespace(service="vault", url=f"https://{host}:8200",
                                          expect_hostname=host, confirm=f"initialize vault {host}",
                                          archive_dir=archive, ca="test-ca")
                def reply(req, timeout):
                    self.assertEqual(req.host, f"{host}:8200")
                    if req.selector == "/v1/sys/init":
                        if req.get_method() == "GET": return Response({"initialized": False})
                        return Response({"keys_base64": ["fake"] * 5, "root_token": "fake-root"})
                    if req.selector == "/v1/sys/unseal": return Response({"sealed": False})
                    self.assertEqual(req.selector, "/v1/auth/token/lookup-self")
                    return Response({"data": {"policies": ["root"] if accept else []}})
                opener = Mock()
                opener.open.side_effect = reply
                with (patch.object(init, "ROOT", root),
                      patch.object(init.ssl, "create_default_context", return_value=None),
                      patch.object(init.urllib.request, "build_opener", return_value=opener),
                      patch.object(init.subprocess, "check_output", return_value=b'{"encrypted":true}'),
                      patch.object(init, "encrypt", return_value=b"mock-new-ciphertext")):
                    if accept:
                        init.run(args)
                    else:
                        with self.assertRaises(SystemExit):
                            init.run(args)
                self.assertEqual(target.read_text(), "mock-new-ciphertext" if accept else "mock-old-ciphertext")
                self.assertEqual(next(archive.glob("*-previous-*")).read_text(), "mock-old-ciphertext")
                self.assertEqual(next(archive.glob("*-new-*")).read_text(), "mock-new-ciphertext")

    def test_wrong_confirmation_never_opens_a_connection(self):
        args = argparse.Namespace(service="consul", url="https://isolated.test:8501",
                                  expect_hostname="isolated.test", confirm="wrong")
        with patch.object(init.urllib.request, "build_opener") as opener:
            with self.assertRaises(SystemExit): init.run(args)
            opener.assert_not_called()


if __name__ == "__main__":
    unittest.main()
