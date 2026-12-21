# Longhorn on-site and off-site backups

- TrueNAS NFS is the on-site target and remains Longhorn's default.
- Cloudflare R2 target `r2-offsite` uses private bucket `sinless-rke2-longhorn-offsite` and a dedicated bucket-scoped credential.
- Registering both backup targets does not automatically duplicate a volume's backups: the Longhorn backup action uses the volume's assigned target. Existing volume assignments were not changed.
- The R2 test uses only a disposable volume. Production recurring backups and the mechanism for a second copy are not enabled by this setup.

## Recovery bootstrap

After Longhorn is installed, from an authorized operator environment:

```sh
sops decrypt Kubernetes/apps/platform/storage/longhorn/secrets/longhorn-r2-offsite.sops.yaml | kubectl apply --server-side -f -
kubectl apply --server-side -f Kubernetes/apps/platform/storage/longhorn/r2-offsite/backup-target.yaml
kubectl -n longhorn-system get backuptargets.longhorn.io
```

Use the production cluster context explicitly before applying. Flux is configured to load the Kubernetes-only age identity. The Longhorn Git source and Kustomization require the encrypted manifests to be published before activation. Until then, the manual bootstrap above is available. Keep both Flux age identities recoverable outside the cluster. The workload consumes a Kubernetes Secret; SOPS protects the source in Git, not the live datastore. Do not add an object-level expiration rule to Longhorn backup blocks: incremental backups can share blocks. Manage and verify recovery retention at the backup level.

## Next production gate

Schedule the on-site backups for an explicit set of PVCs and prove an isolated restore. For a second copy that preserves the existing target, evaluate a read-only TrueNAS dataset snapshot as the source of an encrypted off-site backup; prove the complete NFS backup store can be reconstructed into an isolated export and restored before scheduling it. Keep Vault and Consul raft snapshot policies separate.

## Verification

A disposable Longhorn volume was backed up to R2, restored into a different PVC, and its marker file matched exactly.
