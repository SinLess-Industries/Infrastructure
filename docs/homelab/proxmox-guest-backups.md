# Proxmox guest backups

Datacenter → Backup schedules the following running guests to the
`homelab-pbs` datastore. Times are Proxmox local time (Mountain time).

| Job | Time | Guests |
| --- | --- | --- |
| homelab-pbs-guests-pve-03 | 00:05 | 240, 244, 252, 255 |
| homelab-pbs-guests-pve-02 | 01:15 | 241, 243, 245 |
| Existing homelab job | 02:30 | 101, 103, 257 |
| homelab-pbs-guests-pve-04 | 03:15 | 253, 254, 256 |
| homelab-pbs-guests-pve-01 | 04:15 | 242, 251 |

The four new jobs use snapshot mode at 50 MiB/s per job. Review job membership
when moving VMs across Proxmox nodes. Retention is managed centrally by the
existing PBS prune job (last 7, weekly 4, monthly 3); weekly integrity
verification is unchanged. Check datastore utilization after the initial run
and after retention/garbage collection. Do not prune manually just to free space.

CT 101's existing job covers the PBS server's root filesystem only, not its
datastore mount. VM 9257 is a stopped Prometheus recovery drill, not a production
guest. Talos VM disk snapshots are crash-consistent, not a coordinated etcd
backup. Keep application-level and offsite backups independent of PBS.

To verify: check Datacenter → Backup for enabled jobs, and the PBS datastore
Contents for one recent snapshot per VM. For a restore drill use a different
VM ID with networking disconnected. Do not boot restored production identities
on the live network. The first full nightly cycle will be verified separately.
