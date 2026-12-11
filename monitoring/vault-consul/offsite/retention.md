# R2 retention and secondary recovery

The private `sinless-vault-offsite` and `sinless-consul-offsite` buckets
lock objects under `vault/raft/` and `consul/raft/` for 30 days from
creation and expire them after 90 days. The rules cover existing and
new snapshots. The default multipart cleanup rule was preserved. Other
buckets were not changed.

The lock prevents object deletion or overwrites while active. The scheduled
jobs use bucket-scoped object credentials, not bucket-admin credentials.
Cloudflare administrators who can edit the lock configuration can change
it, so this is not protection against compromise of the Cloudflare account.

On December 11, 2026, R2 rejected deletion of one disposable marker in each
locked prefix. Both scheduled jobs were invoked manually afterward and
successfully wrote and read back fresh snapshots. They remain on their
nightly timers. The small marker objects will expire automatically.

[Cloudflare R2 bucket locks](https://developers.cloudflare.com/r2/buckets/bucket-locks/)
and [object lifecycles](https://developers.cloudflare.com/r2/buckets/object-lifecycles/).

Both post-lock R2 objects were verified against their SHA-256 receipts and
restored on PVE-03 in separate loopback-only network namespaces. Vault
unsealed using the production recovery shares and exposed the expected
KV, Kubernetes and Consul mounts; Consul recovered 16 catalog service
names and its ACLs. The production clusters were not restored or restarted.
The desktop prepared the temporary encrypted transfer; it remains the
source of the age identity. This verifies a second restore host, not
independent key custody. Keep an offline recovery kit to remove that
remaining dependency.
