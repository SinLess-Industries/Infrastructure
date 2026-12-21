# Proxmox | Configuration Backup

Required before a selected apply. The node needs `/usr/bin/age` and the
controller needs a recovery public recipient; this role never installs a
prerequisite or reads a private identity. It copies the selected cluster,
network, SSH and host configuration into a tar stream encrypted on-node
before transfer. The output is stored under ignored `.outputs`, not on
Recovery and not in Git. This is not an atomic export of every Proxmox
database and is not a VM backup.

Test the recovery identity and inspect the manifest on an isolated,
authorized recovery system: `age -d -i IDENTITY ARCHIVE | tar -tf -`.
Extract only to a private scratch directory and review files individually.
Do not extract over a live cluster or copy another node's private keys.
