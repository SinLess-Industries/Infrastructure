# Proxmox VM Terraform module

Creates one QEMU VM. Use it directly or call it with `for_each` and stable keys.
The calling environment configures the Proxmox provider, credentials, and state
backend. This module declares its provider requirement but configures no provider
and stores no credentials.

## Example: Debian cloud image

From a root under `terraform/environments/<environment>`:

```hcl
module "example_vm" {
  source = "../../modules/proxmox-vm"

  vm = {
    name       = "debian-lab"
    node_name  = "pve-04"
    vm_id      = 991 # Example only: check cluster-wide availability.
    cores      = 2
    memory_mib = 2048

    disks = [{
      datastore_id = "local-lvm"
      size_gib     = 16
      import_from  = "local:import/debian-amd64.qcow2"
    }]
    networks = [{ bridge = "vmbr0" }]
    cloud_init = {
      datastore_id = "local-lvm"
      ipv4         = [{ address = "dhcp" }]
    }
  }
}
```

Stage the image on the target host first. For a static address, use an IPv4
CIDR and gateway under `cloud_init.ipv4`, in NIC order, and check reservations
before applying. Reference pre-staged cloud-init snippets with
`user_data_file_id`; don't put credentials in user data.

## ISO, UEFI, and boot order

For an installer, leave `import_from` and `cloud_init` out and attach an
`iso = { file_id = "local:iso/talos-amd64.iso" }`. Set
`efi_datastore = "local-lvm"` and `machine = "q35"` for the Talos-style UEFI
configuration. EFI Secure Boot keys are not pre-enrolled. Set
`boot_order = ["ide2", "scsi0"]` to start with the installer, then put the disk
first once installation is complete. Without an explicit order, only the first
disk is bootable. For additional disks, assign unique interfaces such as
`scsi1`. The default ISO slot is `ide2`; use a different slot if also using
cloud-init.

VMs start stopped, with autostart off, Proxmox deletion protection on, and
Terraform `prevent_destroy` while the resource remains configured. Set
`started` and `on_boot` explicitly when needed. Enable the guest agent only
after its OS package is available. NICs are opt-in. Output values are
`id`, `vm_id`, `name`, and `node_name`.

## Checks and adoption

```sh
terraform -chdir=terraform/modules/proxmox-vm init -backend=false
terraform -chdir=terraform/modules/proxmox-vm validate
terraform -chdir=terraform/modules/proxmox-vm test
```

Tests use a mock provider and never contact Proxmox. Provider 0.125.1 requires
the NIC `enabled` field in list assignments even though it is deprecated.

Existing Talos and PowerDNS VMs are not migrated. To adopt an existing VM,
match its current configuration, add a Terraform `moved` block for the exact
old and new addresses, and verify a no-replacement plan before applying.
Review deletes, replacements, and unexpected in-place changes separately.
