# Longhorn staging acceptance

Run `bash scripts/check-staging-longhorn.sh` from the Infrastructure repository.
It provisions a disposable 1 GiB volume, checks for a healthy replica on each
staging node, then moves the mount and compares the SHA-256 of the test file.
Node anti-affinity remains strict. Staging shares one zone and one physical
hypervisor, so this test does not demonstrate a physical host or zone failure.

To also exercise backup and restore, prepare a disposable S3-compatible service
named `staging-longhorn-backup` in the same namespace, reachable only via
ClusterIP on port 9000. Create a private `longhorn-staging` bucket there. Set the
staging default BackupTarget to `s3://longhorn-staging@us-east-1/`, with a
staging-only secret named `staging-longhorn-backup-credentials` containing the
S3 access and secret keys and an `AWS_ENDPOINTS` of
`http://staging-longhorn-backup.staging-longhorn.svc.cluster.local:9000`.
Never use production endpoints or credentials.

Run `bash scripts/check-staging-longhorn.sh --backup-restore`. After the backup
completes, it deletes the disposable original volume, restores into a new
volume, mounts it, and checks the file checksum. It then removes its test
objects. Reset the staging BackupTarget and remove the temporary object store
and credentials when done. This is a Longhorn backup interoperability test, not
an offsite disaster recovery drill.
