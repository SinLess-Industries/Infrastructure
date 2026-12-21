module "truenas_kubernetes_storage" {
  source = "../../modules/truenas-kubernetes-storage"
}

output "truenas_kubernetes_data" {
  description = "Existing NAS data endpoint for Kubernetes PVCs; no guest disk or NAS change."
  value       = module.truenas_kubernetes_storage.app_data
}

output "longhorn_onsite_backup_target" {
  description = "Separate TrueNAS backup export. Never use the app NFS share as a Longhorn replica disk."
  value       = module.truenas_kubernetes_storage.longhorn_backup_target
}
