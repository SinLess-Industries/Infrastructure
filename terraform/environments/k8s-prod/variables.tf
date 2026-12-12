variable "proxmox_endpoint" {
  type    = string
  default = "https://pve-03.local.sinlessindustries.com:8006"
  validation {
    condition     = startswith(var.proxmox_endpoint, "https://")
    error_message = "Use the HTTPS endpoint of a trusted Proxmox node."
  }
}

variable "network_verified" {
  description = "Set only after verifying LAN exclusions/reservations, the VIP and the Proxmox VM IDs."
  type        = bool
  default     = false
}

variable "api_vip" {
  description = "Unused IPv4 on the VM LAN, excluded from DHCP; not the Istio VIP."
  type        = string
  validation {
    condition     = can(cidrnetmask("${var.api_vip}/32"))
    error_message = "The API VIP must be an IPv4 address."
  }
}

variable "talos_version" {
  type    = string
  default = "v1.12.6"
}

variable "kubernetes_version" {
  type    = string
  default = "1.35.0"
}

variable "iso_file_ids" {
  description = "Checksum-verified matching Talos metal-amd64 ISO on both nodes; e.g. local:iso/talos-v1.12.6-amd64.iso."
  type        = map(string)
  validation {
    condition     = alltrue([for host in ["pve-01", "pve-02", "pve-03"] : can(regex("^[^:]+:iso/.+\\.iso$", var.iso_file_ids[host]))])
    error_message = "Provide a Talos ISO file ID for each of pve-01, pve-02 and pve-03."
  }
}

variable "nodes" {
  type = map(object({
    host    = string
    role    = string
    id      = number
    address = string
    mac     = string
    storage = string
    cores   = number
    memory  = number
    disk    = number
    bridge  = optional(string, "vmbr0")
  }))
  validation {
    condition = alltrue([
      for name, node in var.nodes :
      can(regex("^[a-z0-9][a-z0-9-]*[a-z0-9]$", name)) &&
      contains(["pve-01", "pve-02", "pve-03"], node.host) &&
      contains(["controlplane", "worker"], node.role) &&
      node.id >= 100 && node.id == floor(node.id) &&
      can(cidrnetmask("${node.address}/32")) &&
      can(regex("^02(:[0-9a-fA-F]{2}){5}$", node.mac)) &&
      node.cores >= 2 && node.memory >= 4096 && node.disk >= 20
    ])
    error_message = "Use valid node names, approved Proxmox hosts, explicit IDs, IPv4 and locally administered MACs, and adequate resources."
  }
  validation {
    condition = (
      length(distinct([for n in values(var.nodes) : n.id])) == length(var.nodes) &&
      length(distinct([for n in values(var.nodes) : n.address])) == length(var.nodes) &&
      length(distinct([for n in values(var.nodes) : lower(n.mac)])) == length(var.nodes) &&
      length([for n in values(var.nodes) : n if n.role == "controlplane"]) == 3 &&
      length([for n in values(var.nodes) : n if n.role == "worker"]) == 3 &&
      alltrue([for h in ["pve-01", "pve-02", "pve-03"] :
        length([for n in values(var.nodes) : n if n.host == h && n.role == "controlplane"]) == 1
      ]) &&
      alltrue([for n in values(var.nodes) : n.role != "worker" || contains(["pve-02", "pve-03"], n.host)]) &&
      alltrue([for h in ["pve-02", "pve-03"] :
        anytrue([for n in values(var.nodes) : n.host == h && n.role == "worker"])
      ])
    )
    error_message = "Use one control-plane node per host and place three workers across PVE-02 and PVE-03; IDs, IPv4 addresses and MACs must be unique."
  }
}

variable "bootstrap_node" {
  type    = string
  default = "talos-prod-cp-01"
  validation {
    condition     = try(var.nodes[var.bootstrap_node].role == "controlplane", false)
    error_message = "Bootstrap must target a configured control-plane node."
  }
}

variable "management_network" {
  type = object({
    cidr    = string
    gateway = string
    dns     = list(string)
  })
  default = { cidr = "10.42.0.0/24", gateway = "10.42.0.1", dns = ["10.42.0.1"] }
  validation {
    condition     = can(cidrnetmask(var.management_network.cidr)) && length(var.management_network.dns) > 0
    error_message = "Provide an IPv4 management CIDR, gateway and at least one DNS resolver."
  }
}

variable "stage_vms_only" {
  description = "Allow an explicitly targeted VM-only apply so UniFi can see the DHCP clients. Does not authorize Talos configuration or bootstrap."
  type        = bool
  default     = false
}

variable "longhorn_pilot_disks" {
  description = "Dedicated scsi1 data disks for the existing production Longhorn workers. Do not remove them from a live cluster plan."
  type        = map(object({ datastore = string, size_gib = number }))
  default = {
    talos-prod-worker-01 = { datastore = "pve02-disk02", size_gib = 20 }
    talos-prod-worker-02 = { datastore = "Disk_4", size_gib = 20 }
  }
  validation {
    condition = length(var.longhorn_pilot_disks) == 0 || (
      length(var.longhorn_pilot_disks) == 2 &&
      alltrue([for name, disk in var.longhorn_pilot_disks :
        try(var.nodes[name].role == "worker", false) && trimspace(disk.datastore) != "" &&
        disk.size_gib >= 18 && disk.size_gib == floor(disk.size_gib)
      ]) &&
      length(distinct([for name in keys(var.longhorn_pilot_disks) : try(var.nodes[name].host, "")])) == 2
    )
    error_message = "Select two existing workers on separate Proxmox hosts with a datastore and integer data-disk size of at least 18 GiB each."
  }
}

variable "longhorn_expansion_enabled" {
  description = "Attach and mount the second 40 GiB Longhorn disk on both dedicated storage workers."
  type        = bool
  default     = true
}
