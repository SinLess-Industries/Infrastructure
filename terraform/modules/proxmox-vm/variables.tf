variable "vm" {
  description = "One VM; image and snippet IDs refer to files already accessible on the target node."
  nullable    = false
  type = object({
    name          = string
    node_name     = string
    vm_id         = number
    description   = optional(string, "Managed by Terraform")
    tags          = optional(set(string), [])
    started       = optional(bool, false)
    on_boot       = optional(bool, false)
    protection    = optional(bool, true)
    agent_enabled = optional(bool, false)
    cores         = optional(number, 2)
    cpu_type      = optional(string, "x86-64-v2-AES")
    memory_mib    = optional(number, 2048)
    machine       = optional(string)
    os_type       = optional(string)
    scsi_hardware = optional(string, "virtio-scsi-pci")
    efi_datastore = optional(string)
    boot_order    = optional(list(string))
    disks = list(object({
      datastore_id = string
      size_gib     = number
      interface    = optional(string, "scsi0")
      import_from  = optional(string)
      discard      = optional(string)
      iothread     = optional(bool)
      ssd          = optional(bool)
      file_format  = optional(string, "raw")
    }))
    iso = optional(object({
      file_id   = string
      interface = optional(string, "ide2")
    }))
    networks = optional(list(object({
      bridge      = optional(string, "vmbr0")
      mac_address = optional(string)
      vlan_id     = optional(number)
      firewall    = optional(bool, false)
    })), [])
    cloud_init = optional(object({
      datastore_id      = string
      user_data_file_id = optional(string)
      dns_servers       = optional(list(string), [])
      ssh_keys          = optional(list(string), [])
      username          = optional(string, "debian")
      ipv4 = optional(list(object({
        address = optional(string, "dhcp")
        gateway = optional(string)
      })), [])
    }))
  })

  validation {
    condition = (
      can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$", var.vm.name)) &&
      trimspace(var.vm.node_name) != "" &&
      var.vm.vm_id == floor(var.vm.vm_id) &&
      var.vm.vm_id >= 100 && var.vm.vm_id <= 999999999
    )
    error_message = "Use a valid VM hostname, non-empty node name, and integer VM ID between 100 and 999999999."
  }

  validation {
    condition     = var.vm.cores >= 1 && var.vm.cores == floor(var.vm.cores) && var.vm.memory_mib >= 512 && var.vm.memory_mib == floor(var.vm.memory_mib)
    error_message = "Specify at least one whole CPU core and at least 512 MiB of RAM."
  }

  validation {
    condition = (
      length(var.vm.disks) > 0 &&
      length(distinct([for disk in var.vm.disks : disk.interface])) == length(var.vm.disks) &&
      alltrue([for disk in var.vm.disks : disk.size_gib > 0 && disk.size_gib == floor(disk.size_gib) && can(regex("^(scsi|sata|virtio)[0-9]+$", disk.interface)) && trimspace(disk.datastore_id) != ""])
    )
    error_message = "Provide at least one disk, with a distinct scsi/sata/virtio interface, datastore, and positive whole GiB size."
  }

  validation {
    condition = alltrue([
      for nic in var.vm.networks : nic.vlan_id == null ? true : nic.vlan_id >= 1 && nic.vlan_id <= 4094 && nic.vlan_id == floor(nic.vlan_id)
    ])
    error_message = "VLAN IDs must be whole numbers from 1 to 4094."
  }

  validation {
    condition = var.vm.cloud_init == null ? true : (
      length(var.vm.cloud_init.ipv4) <= length(var.vm.networks) &&
      alltrue([for ip in var.vm.cloud_init.ipv4 :
        ip.address == "dhcp" ? ip.gateway == null : can(cidrnetmask(ip.address)) && (ip.gateway == null ? true : can(cidrnetmask("${ip.gateway}/32")))
      ])
    )
    error_message = "Each cloud-init IPv4 entry needs a matching NIC, and must use DHCP without a gateway or an IPv4 CIDR with an optional IPv4 gateway."
  }
}
