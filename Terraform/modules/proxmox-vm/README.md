# Proxmox VM module

Creates one new full clone from a QEMU Cloud-Init template. Call the module
once for each VM, or use a module-level `for_each` in a separate stack.
The module never runs by itself from the repository root.

```hcl
module "example_vm" {
  source      = "../../modules/proxmox-vm"
  name        = "example-vm"
  vm_id       = 4200
  template_id = 9000
  target_node = "pve-03"
  description = "Example Linux guest"
  cpu         = { cores = 4, sockets = 1 }
  memory_mib  = 8192

  network = {
    bridge = "vmbr0"
  }

  cloud_init = {
    storage         = "local-lvm"
    username        = "ubuntu"
    ssh_public_keys = [trimspace(file(pathexpand("~/.ssh/id_ed25519.pub")))]
    ipv4            = { mode = "dhcp" }
    dns_servers     = ["192.0.2.53"]
    search_domain   = "example.internal"
  }

  disks = {
    scsi1 = { storage = "local-lvm", size_gib = 64 }
    scsi2 = { storage = "local-lvm", size_gib = 128 }
  }
}
```

With `disks = {}`, the template's boot disk is preserved and no data disks
are added. The Cloud-Init drive is still attached and is separate from guest
storage. Add one map entry per extra disk. To manage the boot disk's size,
add an entry for `boot_disk_slot` and use its existing storage and at least
its current size. Storage migration and disk shrinking are outside this
module's contract. Explicitly list any other template slots to retain under
`preserve_disk_slots`; ensure the Cloud-Init slot is available or already
contains a Cloud-Init drive. The template must have Cloud-Init installed
and the desired boot mode set. Example IDs, pool, bridge, and storage are
not reserved or validated against a live cluster.

IPv4 supports DHCP/static, IPv6 supports SLAAC/static/DHCP, and either family
can be disabled. For static, specify `address` as CIDR and optionally
`gateway`. Optional Cloud-Init user, network, meta, or vendor snippets are
references to files already on Proxmox snippet storage. A user or network
snippet replaces the corresponding generated settings; use it only when you
intend that override. No password input is provided.

VMs are stopped and deletion-protected by default. The module refuses to
implicitly adopt a same-name unmanaged guest. It does not run an apply,
configure the host, install credentials, or create any resource pool.

Validate with the pinned provider and run `terraform test` from the module
directory. The tests use a mocked provider and do not connect to Proxmox.
