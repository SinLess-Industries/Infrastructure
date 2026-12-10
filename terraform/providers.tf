terraform {
  required_version = ">= 1.11.0, < 2.0.0"
  required_providers {
    proxmox    = { source = "bpg/proxmox", version = "0.125.1" }
    talos      = { source = "siderolabs/talos", version = "0.12.0" }
    grafana    = { source = "grafana/grafana", version = "4.57.0" }
    cloudflare = { source = "cloudflare/cloudflare", version = "5.30.0" }
    google     = { source = "hashicorp/google", version = "8.12.0" }
    aws        = { source = "hashicorp/aws", version = "6.75.0" }
  }
}
