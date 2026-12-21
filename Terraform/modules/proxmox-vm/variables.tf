variable "name" {
  description = "Unique Proxmox guest name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$", var.name))
    error_message = "Use a 1–63 character hostname with letters, numbers, and interior hyphens."
  }
}

variable "vm_id" {
  description = "Explicit unused Proxmox VM ID."
  type        = number
  nullable    = false

  validation {
    condition     = var.vm_id >= 100 && var.vm_id <= 999999999 && floor(var.vm_id) == var.vm_id
    error_message = "vm_id must be an integer between 100 and 999999999."
  }
}

variable "template_id" {
  description = "ID of an existing QEMU Cloud-Init template."
  type        = number
  nullable    = false

  validation {
    condition     = var.template_id >= 100 && var.template_id <= 999999999 && floor(var.template_id) == var.template_id
    error_message = "template_id must be a valid Proxmox VM ID."
  }
}

variable "target_node" {
  description = "Exact Proxmox node name, rather than its API hostname."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9.-]*$", var.target_node))
    error_message = "Specify the exact Proxmox node name."
  }
}

variable "description" {
  description = "Optional VM description shown in Proxmox. Do not put secrets here."
  type        = string
  default     = null
}

variable "pool" {
  description = "Optional destination resource pool, such as a dedicated Terraform pool."
  type        = string
  default     = null
}

variable "cpu" {
  description = "CPU topology and optional Proxmox CPU model."
  type = object({
    cores   = number
    sockets = optional(number, 1)
    type    = optional(string)
  })
  nullable = false

  validation {
    condition     = var.cpu.cores >= 1 && floor(var.cpu.cores) == var.cpu.cores && var.cpu.sockets >= 1 && floor(var.cpu.sockets) == var.cpu.sockets
    error_message = "CPU cores and sockets must both be positive integers."
  }
}

variable "memory_mib" {
  description = "Fixed RAM in MiB. Ballooning defaults to disabled."
  type        = number
  nullable    = false

  validation {
    condition     = var.memory_mib >= 128 && floor(var.memory_mib) == var.memory_mib
    error_message = "memory_mib must be an integer of at least 128."
  }
}

variable "network" {
  description = "Primary VirtIO NIC configuration."
  type = object({
    bridge   = string
    vlan_id  = optional(number)
    firewall = optional(bool, true)
  })
  nullable = false

  validation {
    condition     = trimspace(var.network.bridge) != "" && (var.network.vlan_id == null ? true : var.network.vlan_id >= 1 && var.network.vlan_id <= 4094 && floor(var.network.vlan_id) == var.network.vlan_id)
    error_message = "Provide a bridge and, if set, an integer VLAN ID from 1 to 4094."
  }
}

variable "boot_disk_slot" {
  description = "Template boot disk slot. Preserve it by default or manage it via disks."
  type        = string
  default     = "scsi0"
  nullable    = false

  validation {
    condition     = can(regex("^(ide[0-2]|sata[0-5]|scsi([0-9]|[12][0-9]|30)|virtio([0-9]|1[0-5]))$", var.boot_disk_slot))
    error_message = "boot_disk_slot must be a supported Proxmox disk slot."
  }
}

variable "preserve_disk_slots" {
  description = "Additional populated template slots to leave unmanaged."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = (
      alltrue([
        for slot in var.preserve_disk_slots :
        can(regex("^(ide[0-2]|sata[0-5]|scsi([0-9]|[12][0-9]|30)|virtio([0-9]|1[0-5]))$", slot))
      ])
    )
    error_message = "Every explicitly preserved disk must have a supported Proxmox slot."
  }
}

variable "disks" {
  description = "Managed disks keyed by Proxmox slot; empty preserves the template boot disk only."
  type = map(object({
    storage  = string
    size_gib = number
    format   = optional(string)
    backup   = optional(bool, true)
    discard  = optional(bool, false)
    iothread = optional(bool, false)
    ssd      = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition = (
      alltrue([
        for slot, d in var.disks :
        can(regex("^(ide[0-2]|sata[0-5]|scsi([0-9]|[12][0-9]|30)|virtio([0-9]|1[0-5]))$", slot)) &&
        trimspace(d.storage) != "" && d.size_gib >= 1 && floor(d.size_gib) == d.size_gib &&
        (d.format == null ? true : contains(["raw", "qcow2", "vmdk"], d.format))
      ])
    )
    error_message = "Each managed disk needs a supported slot, storage, a positive whole GiB size, and a valid optional format."
  }
}

variable "cloud_init" {
  description = "Cloud-Init disk and native guest configuration. Use public SSH keys, never private keys or passwords."
  type = object({
    storage         = string
    drive_slot      = optional(string, "ide2")
    username        = string
    ssh_public_keys = list(string)
    ipv4 = optional(object({
      mode    = optional(string, "dhcp")
      address = optional(string)
      gateway = optional(string)
    }), {})
    ipv6 = optional(object({
      mode    = optional(string, "none")
      address = optional(string)
      gateway = optional(string)
    }), {})
    dns_servers      = optional(list(string), [])
    search_domain    = optional(string)
    upgrade_packages = optional(bool, false)
    snippets         = optional(map(string), {})
  })
  nullable = false

  validation {
    condition     = trimspace(var.cloud_init.storage) != "" && can(regex("^(ide[0-2]|sata[0-5]|scsi([0-9]|[12][0-9]|30))$", var.cloud_init.drive_slot))
    error_message = "The Cloud-Init drive needs storage and an IDE, SATA, or SCSI slot."
  }

  validation {
    condition = (
      can(regex("^[a-z_][a-z0-9_-]{0,30}$", var.cloud_init.username)) &&
      var.cloud_init.username != "root" && length(var.cloud_init.ssh_public_keys) > 0 &&
      alltrue([for key in var.cloud_init.ssh_public_keys : can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh.com|sk-ecdsa-sha2-nistp256@openssh.com) [A-Za-z0-9+/=]+( [^\\r\\n]*)?$", trimspace(key)))])
    )
    error_message = "Provide a non-root Linux username and at least one single-line OpenSSH public key."
  }

  validation {
    condition = (
      contains(["dhcp", "static", "none"], var.cloud_init.ipv4.mode) &&
      contains(["auto", "dhcp", "static", "none"], var.cloud_init.ipv6.mode) &&
      (var.cloud_init.ipv4.mode != "none" || var.cloud_init.ipv6.mode != "none")
    )
    error_message = "Enable IPv4 DHCP/static or IPv6 DHCP/SLAAC/static on the primary NIC."
  }

  validation {
    condition = (
      (var.cloud_init.ipv4.mode == "static" ?
        try(can(cidrhost(var.cloud_init.ipv4.address, 0)) && !strcontains(var.cloud_init.ipv4.address, ":"), false) :
      var.cloud_init.ipv4.address == null && var.cloud_init.ipv4.gateway == null) &&
      (var.cloud_init.ipv4.gateway == null ? true : can(cidrnetmask("${var.cloud_init.ipv4.gateway}/32"))) &&
      (var.cloud_init.ipv6.mode == "static" ?
        try(can(cidrhost(var.cloud_init.ipv6.address, 0)) && strcontains(var.cloud_init.ipv6.address, ":"), false) :
      var.cloud_init.ipv6.address == null && var.cloud_init.ipv6.gateway == null) &&
      (var.cloud_init.ipv6.gateway == null ? true :
      strcontains(var.cloud_init.ipv6.gateway, ":") && can(cidrhost("${var.cloud_init.ipv6.gateway}/128", 0)))
    )
    error_message = "Only static modes accept addresses and gateways; match the family and include CIDR on the address."
  }

  validation {
    condition = (
      alltrue([
        for ip in var.cloud_init.dns_servers :
        can(cidrhost("${ip}/${strcontains(ip, ":") ? "128" : "32"}", 0))
        ]) && (var.cloud_init.search_domain == null ? true :
      can(regex("^[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9.]$", var.cloud_init.search_domain)))
    )
    error_message = "DNS servers must be IP addresses and the optional search domain must be a DNS suffix."
  }

  validation {
    condition = (
      alltrue([
        for kind, reference in var.cloud_init.snippets :
        contains(["user", "network", "meta", "vendor"], kind) &&
        can(regex("^[A-Za-z0-9_.-]+:snippets/[A-Za-z0-9_.-]+$", reference)) &&
        !endswith(reference, "/..") && !endswith(reference, "/.")
      ])
    )
    error_message = "Optional snippet overrides must be user/network/meta/vendor references of the form storage:snippets/file."
  }
}

variable "power_state" {
  description = "Power state after creation. New VMs stay stopped unless explicitly started."
  type        = string
  default     = "stopped"

  validation {
    condition     = contains(["running", "stopped"], var.power_state)
    error_message = "power_state must be running or stopped."
  }
}

variable "start_at_node_boot" {
  description = "Start this guest when the Proxmox node starts."
  type        = bool
  default     = false
}

variable "protection" {
  description = "Enable Proxmox deletion protection."
  type        = bool
  default     = true
}

variable "qemu_guest_agent" {
  description = "Enable the Proxmox guest agent setting; only use if installed in the template."
  type        = bool
  default     = false
}
