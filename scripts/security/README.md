# Secret scanning

The pre-commit hook checks the staged version of each changed file, not
unstaged edits. Install it from the repository root:

```sh
Ansible/.venv/bin/pre-commit install --install-hooks
```

CI runs the same pinned scanner on the committed file tree and the new commit
range for a push or pull request. A manual run checks the current tree and tip
commit. Run `python3 scripts/security/scan-secrets.py history` to explicitly
scan all reachable history. The workflow starts after it is pushed to GitHub. It uses a read-only
token and never uploads a findings artifact. Scanner output redacts findings.

Only complete SOPS ciphertext scalars are exempted. Other values in encrypted
YAML files are still scanned. Keep the local plaintext age bootstrap manifest
ignored. If a real secret ever enters Git, revoke or rotate it before cleaning
the history; removing a file from the latest commit is not enough.

The scanner verifies its pinned upstream archive digest and caches the archive
locally. If a download or verification fails, checks fail instead of silently
allowing the commit.
