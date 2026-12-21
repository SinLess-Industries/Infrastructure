# Proxmox | Guarded Updates

The default is a read-only APT simulation using existing index data, with a
digest per node. Index refresh is an explicit operator action before
preview. No removals, downgrades, held-package changes, or Proxmox major
upgrades are permitted by this workflow.

Use the audited sequence pve-03, then pve-01, then pve-04. An apply must
target exactly one node, pass the live audit, have no competing storage
operation, use the current plan digest, and provide exact volumes in
`proxmox_updates_verified_snapshots` from a verification or restore
independently checked by the operator. The role also checks PBS reports
each volume and it is recent. It takes a fresh encrypted configuration
backup before packages change. Package maintainer scripts may restart
services, so only apply in an approved window. This play never reboots.

After each node, review guest application health and DNS from the network
before choosing the next node. In particular, schedule Project Cal
maintenance separately before any reboot of pve-04.
