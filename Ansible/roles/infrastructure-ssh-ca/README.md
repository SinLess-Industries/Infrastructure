# Infrastructure SSH | Local Certificate Authorities

This localhost role prepares separate OpenSSH Ed25519 host and user CAs for
VMs and hypervisors. It never copies private keys to servers, signs a remote
key, or edits a server configuration. It does not replace the old
single-CA workflow or enable server trust.

Preview on SinLessDesktop:

```sh
task ansible:setup-infrastructure-ssh-cas -- --check
```

Create missing CAs locally as `sinless777` (no password prompt):

```sh
task ansible:setup-infrastructure-ssh-cas -- -e '{"ssh_infrastructure_ca_apply":true}'
```

The role reads the two distinct passphrases from
`Ansible/group_vars/all/ssh/.ssh-ca-passphrases.sops.json` using the
controller's private age identity. Keep only the SOPS ciphertext in Git.
Preview does not decrypt the file. Applying does not rotate existing keys.
The keys stay in
`~/.config/sinless-workstation/ssh-ca/`, with an owner-only directory and
private keys at mode 0600. Do not copy these signing identities to Recovery,
a VM, Git, or an unencrypted shared drive.

The separate host CA signs existing machine host public keys. The host's
OpenSSH certificate must name the exact management FQDN. Add verified VM
names to `ssh_infrastructure_ca_hostnames` as needed. The generated public
trust overlay lists only those names. Ansible's Proxmox inventory uses that
overlay when present, while retaining its existing raw host-key pins.

The user CA signs client public keys with short validity. Deploy only its
public key at `ssh_infrastructure_trusted_user_ca_path` in a later,
separately reviewed change, with explicit login principals. Test access in a
second session before changing any current trust. Do not replace Proxmox's
own node-to-node keys. Both CAs are independent of Cloudflare/HTTPS.
