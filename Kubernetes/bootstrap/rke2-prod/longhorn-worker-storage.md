# Control-plane storage isolation

The three RKE2 servers register with `node.longhorn.io/create-default-disk=false`.
Both Longhorn release definitions require explicit disk opt-in. Do not opt in a
control-plane node or use its OS filesystem for replicas.

On a worker, verify a dedicated supported filesystem is an actual mount
before enrolling it. Use `node.longhorn.io/create-default-disk=config` with
`node.longhorn.io/default-disks-config` listing the verified disk. Do not
point it at the worker root filesystem or the TrueNAS NFS application share.
If no worker disks are enrolled, leave Longhorn PVC provisioning unavailable
rather than falling back to node OS disks.

Before restoring workloads, confirm that every Longhorn control-plane node
has an empty `spec.disks`, confirm that replica placements are only on
eligible worker disks, and test backup/restore using a disposable volume.
Keep the TrueNAS onsite backup export separate from application data.
