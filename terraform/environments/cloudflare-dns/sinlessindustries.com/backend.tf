terraform {
  required_version = ">= 1.11.0, < 2.0.0"
  required_providers {
    cloudflare = { source = "cloudflare/cloudflare", version = "5.30.0" }
  }
  backend "s3" {
    bucket                      = "sinless-industries"
    key                         = "terraform-state/cloudflare-dns/sinlessindustries.com/terraform.tfstate"
    region                      = "auto"
    use_lockfile                = true
    endpoints                   = { s3 = "https://9517bf561f1f713ab87d1523193c7cc5.r2.cloudflarestorage.com" }
    use_path_style              = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}
locals {
  zone_id = "69b326b579d8433b687a3f809cd7037c"
}
