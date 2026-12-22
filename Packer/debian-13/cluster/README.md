# Debian 13 Proxmox Cloud-Init templates

The cluster build uses Packer 1.16.3 and pins the Proxmox plugin to 1.2.4.
It takes Debian's signed and checksum-verified amd64 netinst ISO, installs a
minimal Debian system in a new QEMU VM, and converts it to a template. This
workflow consumes the upstream installer ISO; it doesn't rebuild the ISO.

| Node | Template name | VMID | Guest disks and Cloud-Init storage |
| --- | --- | --- | --- |
| pve-01 | debian-13-template-pve-01 | 9011 | local-lvm |
| pve-03 | debian-13-template-pve-03 | 9013 | Disk_4 |
| pve-04 | debian-13-template-pve-04 | 9014 | local-lvm |

The ISO must be pre-staged and verified on each node as
`local:iso/debian-13.8.0-amd64-netinst.iso` with the SHA-256 shown in
`template.pkr.hcl`. Start from Debian's signed checksum manifest. Build
from a controller reachable from the guests on vmbr0, with Packer's short-
lived preseed listener bound to the controller's LAN address.

    task packer:validate:debian-13
    task packer:build:debian-13

The all-node build runs serially. Use `packer:build:debian-13:pve-03` (or the
pve-01/pve-04 variant) for just one node. A build requires
`PACKER_HTTP_ADDRESS` and the environment variables
`PKR_VAR_api_token_id` and `PKR_VAR_api_token_secret`. Use a dedicated,
short-lived token with only the reserved VM, storage, network, and console
permissions required to build. Do not place token values in Git or CLI flags.

Packer's build account logs in using a fresh SSH key. Before sealing a
template, the provisioner removes its authorized key and sudo access, locks
the account, and clears template identity and Cloud-Init instance state.
The templates use a SCSI boot disk. Cloud-Init networking is intentionally
enabled so Terraform clones can choose their own IP and DNS settings.

The build never force-replaces a VM. An occupied VMID or template name is
a blocker; inspect it before choosing another ID. Terraform consumes the
verified node-local template's VMID as `template_id`; it does not manage
or modify the source template.
