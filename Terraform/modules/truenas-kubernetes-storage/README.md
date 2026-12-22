# TrueNAS Kubernetes storage

Terraform describes the existing endpoints without managing the NAS or mounting NFS on the workers. Kubernetes workloads opt in via `storageClassName: truenas-nfs`. Choose a storage backend supported by the workload. The TrueNAS export ACL is managed separately.

New Kubernetes VMs default to a 64 GiB control-plane or 100 GiB worker OS/runtime disk, with SSD emulation enabled. Worker overrides must be 100 GiB; this change does not shrink disks, grow guest partitions, or migrate any data.

The application NFS export is not a Longhorn live replica disk. Longhorn keeps its separate onsite TrueNAS backup target. To remove a Longhorn replica from a worker OS disk, first verify recovery and migrate either the workload to a suitable NAS-backed PVC or the replica to a supported, independent disk.
