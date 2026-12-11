# Offline Vault and Consul recovery kit

Use a mounted USB drive, ideally already encrypted. The builder does not
format the drive. It writes a separately passphrase-encrypted archive. Run
on a trusted machine from an interactive terminal; keep the passphrase
separate from the drive and unplug the drive after verification.

The kit contains the existing age recovery identity, the SOPS-encrypted
Vault and Consul recovery files, checked encrypted copies of both Raft
snapshots, and local restore scripts. It contains no R2 writer, no cloud
account credential, and no plaintext snapshot. Engine binaries are not
bundled; retain signed Vault 2.2.2 and Consul 2.1.1 release archives or
get the matching versions from HashiCorp before an offline drill.

Build with:

```sh
monitoring/vault-consul/offsite/build-offline-kit.sh \
  /run/media/USER/USB_LABEL vault.snap.age consul.snap.age
```

When testing from another machine, extract the passphrase-encrypted archive
into a private RAM-backed directory, not onto its normal disk. Run
`sha256sum -c SNAPSHOTS.sha256`, then use `keys/recovery.agekey` for age and
`SOPS_AGE_KEY_FILE` for SOPS. For each drill, stage its decrypted snapshot as
`source.snap` and its decrypted recovery JSON as `recovery.json` in separate
private subdirectories. Start the matching Python drill in a fresh Linux
network namespace with only loopback enabled, passing the subdirectory
and absolute path to the matching verified binary. Delete the temporary
files afterward. Never restore over a live node as a drill.

This is a point-in-time kit. Refresh the bundled snapshot copies after key
rotation or as needed. For fresher R2 copies, recover access through the
Cloudflare account using a separate recovery process; don't rely on the
backup runner's writer credential. Never keep the only copy of the
passphrase on the same desktop or drive.
