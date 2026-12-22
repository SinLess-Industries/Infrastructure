terraform {
  backend "s3" {
    bucket                   = "sinless-industries"
    key                      = "terraform-state/kubernetes/proxmox/terraform.tfstate"
    workspace_key_prefix     = "terraform-state/kubernetes/workspaces"
    region                   = "auto"
    endpoints                = { s3 = "https://9517bf561f1f713ab87d1523193c7cc5.r2.cloudflarestorage.com" }
    profile                  = "sinless-tfstate-r2"
    shared_credentials_files = ["/proc/self/fd/101"]
    use_path_style           = true
    use_lockfile             = true

    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
  }
}
