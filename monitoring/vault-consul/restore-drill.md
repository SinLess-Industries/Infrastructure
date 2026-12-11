# Vault Raft recovery drill

On December 11, 2026, a current snapshot from the production Raft leader
was restored into a fresh, single-node Vault 2.2.2 instance on the desktop.
The instance ran in a network namespace with only loopback and no route to
production. All three production Vault nodes remained unsealed. This was
an application recovery drill, not a VM boot or cluster failover test.

1. Use the same Vault version and seal method as the source. Validate the
   target cannot reach production before supplying the snapshot or using
   the force-restore endpoint. That endpoint replaces the target's state.
2. Initialize and unseal the temporary target. Wait for its local Raft
   leader before requesting the restore. A successful HTTP response means
   the snapshot was accepted, not that recovery is complete.
3. Wait for Vault to reseal. If initialization is still in progress,
   wait for the API or restart only the isolated target. In this drill,
   restarting the isolated instance let the restored storage settle.
4. Unseal with the source cluster's original SOPS-protected shares.
   Verify an authenticated inventory and the expected engine types without
   printing secret values. This test found KV, Kubernetes, and Consul.
5. Tear down the test instance and remove its temporary files. Snapshot
   material and decrypted recovery inputs were held in RAM and excluded
   from Git. The drill did not create a retained backup schedule or test
   access to Kubernetes or Consul from restored Vault.

[HashiCorp's Raft restore guide](https://developer.hashicorp.com/vault/docs/sysadmin/snapshots/restore)
