variable "proxmox_api_url" {
  type = string
  validation {
    condition     = can(regex("^https://pve-0[134]\\.local\\.sinlessindustries\\.com:8006/api2/json$", var.proxmox_api_url))
    error_message = "Use a verified HTTPS endpoint for PVE01, PVE03, or PVE04."
  }
}

variable "proxmox_api_token_id" {
  type      = string
  sensitive = true
  default   = null
}

variable "proxmox_api_token_secret" {
  type      = string
  sensitive = true
  default   = null
  ephemeral = true
}

variable "cluster_name" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,46}[a-z0-9]$", var.cluster_name))
    error_message = "Use a valid explicit cluster name."
  }
}

variable "bootstrap_user" {
  type = string
}
variable "ssh_public_keys" {
  type = list(string)
}
variable "dns_servers" {
  type = list(string)
}

variable "nodes" {
  type = map(object({
    vm_id       = number
    template_id = number
    target_node = string
    role        = string
    cores       = number
    memory_mib  = number
    # Boot/runtime disk only. Explicit values preserve existing VM sizes.
    disk_gib  = optional(number)
    storage   = string
    bridge    = string
    vlan_id   = optional(number)
    ipv4_cidr = string
    gateway   = string
  }))
  validation {
    condition = (
      length(var.nodes) > 0 &&
      length(distinct([for node in values(var.nodes) : node.vm_id])) == length(var.nodes) &&
      length(distinct([for node in values(var.nodes) : split("/", node.ipv4_cidr)[0]])) == length(var.nodes) &&
      contains([1, 3], length([for node in values(var.nodes) : node if node.role == "control_plane"])) &&
      alltrue([
        for node in values(var.nodes) : (
          node.vm_id >= 9100 && node.vm_id <= 9999 && floor(node.vm_id) == node.vm_id &&
          contains(["control_plane", "worker"], node.role) && (node.disk_gib == null ? true : (node.disk_gib >= 16 && (node.role != "worker" || node.disk_gib == 100))) &&
          can(cidrnetmask(node.ipv4_cidr)) &&
          try({
            pve-01 = [9011, "local-lvm"]
            pve-03 = [9013, "Disk_4"]
            pve-04 = [9014, "local-lvm"]
          }[node.target_node] == [node.template_id, node.storage], false)
        )
      ])
    )
    error_message = "Provide unique guest addresses and IDs 9100–9999, one or three control-plane nodes, the correct local Debian 13 template/storage per host, and 100 GiB for any explicit worker boot disk."
  }
}

variable "start_nodes" {
  description = "Power on existing Kubernetes nodes only after Ansible verification of DHCP safety."
  type        = bool
  default     = false
}

locals {
  node_boot_disk_gib = {
    for name, node in var.nodes : name => coalesce(node.disk_gib, node.role == "worker" ? 100 : 64)
  }
}
