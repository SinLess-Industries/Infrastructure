terraform {
  required_version = ">= 1.10"
}

# This module describes existing storage; it does not administer the NAS or
# mount a share on any host. Kubernetes owns the NFS CSI StorageClass.
output "app_data" {
  description = "TrueNAS NFS endpoint for explicitly opted-in Kubernetes application volumes."
  value = {
    server        = "10.42.0.89"
    share         = "/mnt/backups/kubernetes-data"
    storage_class = "truenas-nfs"
    provisioner   = "nfs.csi.k8s.io"
    nfs_version   = "4.2"
    reclaim       = "Retain"
  }
}

# Backups and live application data use separate exports.
output "longhorn_backup_target" {
  description = "Existing onsite Longhorn backup target, not a live replica disk."
  value       = "nfs://10.42.0.89:/mnt/backups/longhorn"
}
