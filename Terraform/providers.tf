terraform {
  required_version = ">= 1.10"


  required_providers {
    # Proxmox provider for managing Proxmox resources
    proxmox = {
      source  = "Telmate/proxmox"
      version = "3.0.2-rc10"
    }

    # Cloudflare provider for DNS management
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.30.0"
    }

    # Google Cloud provider for managing GCP resources
    google = {
      source  = "hashicorp/google"
      version = "8.12.0"
    }

    # AWS provider for managing AWS resources
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }

    # Azure provider for managing Azure resources

    # Linode provider for managing Linode resources
  }
}

provider "proxmox" {
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = var.proxmox_tls_insecure

  # API stability / timeout tuning
  pm_timeout  = 1800 # 30 minutes to accommodate long-running operations
  pm_parallel = 3

  # Debugging / provider logs
  pm_log_enable = false
  pm_log_file   = "../.logs/terraform-plugin-proxmox.log"
  pm_debug      = true
}

# Credentials come from CLOUDFLARE_API_TOKEN, not from Terraform source.
provider "cloudflare" {}

# Uses the standard AWS credential and region resolution chain.
provider "aws" {}

# Uses Application Default Credentials and Google environment settings.
provider "google" {}
