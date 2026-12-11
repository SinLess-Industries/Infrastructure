# Consul offsite Raft snapshots

PVE-04 backs up Consul every day at 09:00 UTC to the private
`sinless-consul-offsite` R2 bucket under `consul/raft/`. The job uses the
internal CA, reads the Consul leader address, and only makes a snapshot
request to a known server. It encrypts the stream with age before upload
and verifies R2 readback by SHA-256. The age private key stays off PVE-04.
An hourly Cloudflare check alerts in the homelab chat at 26 hours without
a fresh object. The snapshot prefix has a 30-day R2 bucket lock and a 90-day expiration rule. See [retention and secondary recovery](retention.md).

Allocate a fresh bucket-scoped R2 Object Read & Write token and dedicated
Consul snapshot token. Consul's snapshot API requires a management ACL; use
a credential separate from the bootstrap token and keep it host-encrypted.
The backup program makes only GET requests to Consul and does not perform
restores. Install the script and timer alongside the Vault job with
separate state and credentials. The two backups cover different databases.

## Restore test

Use the same Consul version as production. Download a ciphertext object
with authorized R2 read access. In a private tmpfs directory, compare the
ciphertext hash to the backup receipt, decrypt to `source.snap` with
the offline age identity, and decrypt the Consul management recovery file
to `recovery.json`. Never place either plaintext in Git. Run
`consul-restore-drill.py` with the temp directory and absolute path to the
signature-verified Consul binary, inside a fresh network namespace with
only loopback up. It initializes a new one-node cluster, restores the
snapshot there, verifies the original ACL and a catalog entry, and stops
the temporary agent. Remove the temporary inputs after the drill.

On December 11, 2026 the first R2 object passed hash and age checks and
restored to isolated Consul 2.1.1. It recovered 16 catalog service names
and authenticated with its original management ACL. This did not exercise
production clients or restore operational configuration outside Raft.

[Consul snapshot API](https://developer.hashicorp.com/consul/api-docs/snapshot)
