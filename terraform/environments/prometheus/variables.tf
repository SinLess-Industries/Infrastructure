variable "proxmox_endpoint" {
  description = "Trusted Proxmox API URL reachable from the Terraform runner."
  type        = string
  default     = "https://pve-01.local.sinlessindustries.com:8006/"
}

variable "adopt_existing_vms" {
  description = "Enable import of the existing Prometheus replica VM."
  type        = bool
  default     = false
}

variable "primary_candidate" {
  description = "An explicitly reserved VM ID and pre-staged Debian image for a new primary; null stages nothing."
  type = object({
    vm_id             = number
    image_file_id     = string
    datastore_id      = optional(string, "local-lvm")
    disk_gib          = optional(number, 24)
    mac_address       = optional(string)
    user_data_file_id = optional(string)
    ssh_keys          = optional(list(string), [])
    ipv4_address      = optional(string, "dhcp")
    ipv4_gateway      = optional(string)
    dns_servers       = optional(list(string), [])
  })
  default = null

  validation {
    condition = var.primary_candidate == null ? true : (
      !contains([104, 105, 254], var.primary_candidate.vm_id) &&
      trimspace(var.primary_candidate.image_file_id) != ""
    )
    error_message = "Supply a separately reserved VM ID and a staged Debian image. IDs 104, 105, and 254 belong to existing monitoring guests."
  }
}
