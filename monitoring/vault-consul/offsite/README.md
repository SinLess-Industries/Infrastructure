# Vault offsite Raft snapshots

PVE-04 runs the systemd timer at 08:45 UTC daily, outside Vault and
Kubernetes. The job uses the Vault CA, selects the active server without
following redirects, renews a 96-hour periodic token restricted to snapshot
read and self-maintenance, and streams the snapshot into age encryption.
It uploads only ciphertext to the private SinLess Industries R2 bucket
`sinless-vault-offsite` under `vault/raft/`, then re-downloads it and verifies
the SHA-256 digest. The R2 credential only covers that bucket. No public
domains or public development URL are configured. The token and R2 writer
are encrypted as host-bound systemd credentials; the age private key is
never on that backup host. A read-only monitor checks R2 hourly and alerts
in the homelab chat if 26 hours pass without a fresh object.

## Rebuild the job

Install Python 3, curl with SigV4 support, and age. Install the script at
`/usr/local/libexec/vault-offsite-backup.py`, the Vault CA as
`/etc/vault-offsite/vault-ca.crt`, and the two units under
`/etc/systemd/system/`. Provision a fresh periodic orphan Vault token using
the included policy and no default policy. Mint an R2 Object Read & Write
account token scoped only to this bucket; the job needs read to verify the
upload. Use `systemd-creds encrypt --with-key=host --name=<credential>` for
`vault.token` and `r2.json`, where the R2 JSON fields are `access` and
`secret`. Do not put plaintext on disk during provisioning if a pipe or
tmpfs is available. Host-bound credentials have to be reprovisioned if
the host is lost. Vault's periodic token must be reissued after a lapse of
96 hours. Enable the timer only after an on-demand run passes readback.

## Restore

Download only the intended object with separately authorized read access.
Compare the ciphertext SHA-256 with the corresponding backup receipt when
available, then decrypt using the SOPS age identity on a trusted recovery
machine. Keep the decrypted snapshot, shares, and test Raft data in tmpfs.
Use the process in [the isolated recovery drill](../restore-drill.md).
Verify the test instance has loopback only and no routes before using
force restore. Restart only the isolated instance after it reseals, unseal
with the original shares, and verify the KV, Kubernetes, and Consul mount
types without printing values. Do not test against the production nodes.

On December 11, 2026, the first on-demand object was downloaded directly
from R2, matched the recorded digest, decrypted, and successfully restored
and unsealed in an isolated Vault 2.2.2 instance. The snapshot prefix has a 30-day R2 bucket lock and a 90-day expiration rule. See [retention and secondary recovery](retention.md). Consul has a [separate backup job](consul.md).
