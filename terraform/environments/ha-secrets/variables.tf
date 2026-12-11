variable "proxmox_endpoint" {
  description = "Trusted Proxmox API URL reachable from the Terraform runner."
  type        = string
  default     = "https://pve-01.local.sinlessindustries.com:8006/"
}

variable "adopt_existing_vms" {
  description = "Enable import of the three already-running Vault and Consul VMs."
  type        = bool
  default     = false
}
