# Vault and Consul fresh guest setup

This playbook prepares three **fresh Debian guests**. It is not a Terraform
VM creator, an in-place migration, or an automatic restore. Run a drill on an
isolated network first. Never use the example addresses or the active
cluster's addresses for a parallel install.

1. Install Debian and establish trusted operator access. Restrict VLAN and
   firewall ingress: Vault 8200 for approved clients and 8201 between peers;
   Consul 8300 TCP, 8301/8302 TCP+UDP between peers, 8501 TCP and 8600 TCP+UDP
   only for approved clients. Disable swap for Vault Raft.
2. Copy the example inventory locally (outside Git). Set three real peer
   names and IPs, DNS, the datacenter, and matched versions. Confirm the exact
   package revisions with APT. Supply the reviewed HashiCorp archive key,
   a trusted CA and per-host Vault and Consul leaves under the private PKI
   directory. Files expected: ca.pem, hashicorp-archive-keyring.gpg, and
   each inventory host's vault.crt/key and consul.crt/key. The Consul leaf
   needs both the host name and **server.homelab.consul** SAN (adjust the
   datacenter); keep the CA private key off guests. Generate a dedicated
   Consul gossip key with consul keygen and supply it as an encrypted
   controller variable. Do not use a production gossip key in rehearsal.
3. Review the targets with --list-hosts. Enable ha_secrets_confirm_fresh
   only after checking they contain no prior installation or state. Run
   ansible-playbook -i PRIVATE_INVENTORY ansible/playbooks/ha-secrets/setup.yaml
   with the decrypted variables supplied through a protected method, not
   command arguments or repository files. Keep ha_secrets_start false until
   you review Package, TLS, bind addresses and firewalls. Rerun with start
   enabled before either service initializes its data. Once data exists the
   playbook intentionally refuses to reconfigure the node.
4. For a **fresh** cluster, confirm all three Consul servers see each other
   and elect a leader. Confirm Vault is uninitialized at the designated
   first server. Run initialize.py separately for each service on the
   operator machine with --url, --ca, --expect-hostname, --confirm and
   an owner-only --archive-dir outside Git. Example confirmation:
   “initialize vault secrets-a.example.invalid”. Initialization is never
   called by the playbook. Never run this on a restore or a live cluster.
5. The helper saves old and new encrypted copies off checkout, then replaces
   the active secret-configs/vault-recovery.sops.yaml or
   secret-configs/consul-management.sops.yaml after verification. It will
   not commit or push them. Keep archive and SOPS identities outside Git and
   validate compatibility with recovery tooling before separately approving
   any Git update. **Infrastructure is a public repository.** Do not put
   fresh recovery material in a public remote. If an init request timed out
   or encryption failed after issuance, stop before retrying; inspect service
   state from the operator console and preserve any encrypted pending record.
6. Unseal only with the new shares on a fresh Vault cluster. Unseal and join
   the other Vault servers and verify three Raft voters. Configure scoped
   Consul agent/client ACL tokens and DNS policy; never configure the
   management token as an agent default. Verify all authenticated health
   checks, backup configuration and restore rehearsal before cutover.

## Recover existing data instead

Use the matching service versions and the established isolated restore sequence
in monitoring/vault-consul/offsite. Use the encrypted secret-configs recovery
files whose keys match the snapshot generation. Unseal shares and management
credentials remain controller-only and must not be templated onto guests,
logged, or passed as shell arguments. Do not use fresh initialization on an
original cluster or substitute new shares for old snapshots. Restore the old
encrypted archive before an old-generation recovery if the active files were
replaced. Vault's integrated Raft and Consul's Raft are separate.
