run "storage_contract" {
  command = plan

  assert {
    condition     = output.app_data.share == "/mnt/backups/kubernetes-data" && output.app_data.storage_class == "truenas-nfs" && output.app_data.reclaim == "Retain"
    error_message = "Application data must use the retained TrueNAS Kubernetes-data StorageClass."
  }

  assert {
    condition     = output.longhorn_backup_target != format("nfs://%s:%s", output.app_data.server, output.app_data.share)
    error_message = "Longhorn backups must remain separate from application data."
  }
}
