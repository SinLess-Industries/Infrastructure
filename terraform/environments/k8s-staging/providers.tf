terraform {
  required_version = ">= 1.11.0, < 2.0.0"
  required_providers {
    proxmox = { source = "bpg/proxmox", version = "0.125.1" }
    talos   = { source = "siderolabs/talos", version = "0.12.0" }
  }
}

provider "proxmox" {
  endpoint = "https://pve-04.local.sinlessindustries.com:8006/"
  insecure = false
}
