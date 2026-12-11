# Longhorn and Velero pilot

The manifests live under [Longhorn](../../kubernetes/namespaces/longhorn-system/longhorn) and [Velero](../../kubernetes/namespaces/velero/velero). Both Helm releases are installed directly on the live cluster. The Flux HelmRelease definitions remain suspended and outside the production reconciliation tree. The live backup schedules do not depend on Flux.

## Rebuild and validation checklist

1. Restore Flux OCI reconciliation. Resolve both `kubernetes.default.svc.cluster.local` and `ghcr.io` from ordinary pods on each worker. Verify Cilium endpoint connectivity across the two physical hosts and verify a fresh artifact has reconciled successfully. Kubernetes node Ready alone does not verify pod traffic.
2. Use Terraform to attach a dedicated data disk to one worker on each physical host. Initial candidates: worker-01 on PVE-02 and worker-02 on PVE-03. Worker-03 shares PVE-02 with worker-01. Confirm the assignments and available storage before building the plan. Do not touch any boot disk.
3. Prepare the matching Talos Image Factory installer with `siderolabs/iscsi-tools` and `siderolabs/util-linux-tools`. Upgrade only one worker at a time and verify extensions, iSCSI, and node readiness. Mount the data disks at `/var/mnt/longhorn` using a selector that matches only the added disk, never a wildcard that could select a boot device.
4. Label eligible workers for Longhorn disk creation only after verifying the mount. Ensure the Longhorn node zone topology represents the physical Proxmox hosts before enabling hard zone anti-affinity for the pilot replicas. When rebuilding, start with a non-default two-replica StorageClass until placement is verified. Confirm the two replicas actually land on separate hosts.
5. Write a checksum-known file to a disposable volume; stop the writer and recreate it on the other eligible worker. Verify the checksum and both replica locations.

## Initial preflight findings (historical)

- All three Talos workers report only a boot disk and no installed system extensions. Do not enable Longhorn until the dedicated disks and extensions are verified.
- The Image Factory published the checked Talos v1.12.6 installer for the [pilot schematic](../../kubernetes/namespaces/longhorn-system/longhorn/talos-schematic.example.yaml): `factory.talos.dev/installer/613e1592b2da41ae5e265e8789429f22e121aab91cb4deb6bc3c0b6262961245@sha256:69980fbf81254416d38d5117742d2a2e09f4368a4551e06b623d2dbb52ac86e0`. It has not been installed.
- Both CoreDNS replicas were on CP-02. A test pod on worker-01 resolved internal names but not GHCR; worker-02 failed both through CoreDNS, but resolved GHCR directly via the LAN resolver. The Cilium probe reported only 2/6 endpoints reachable from worker-02. Treat upstream DNS and cross-host pod traffic as separate failures until both pass.
- A temporary worker-02 checksum-offload test and CP-02 resolver test did not restore Flux reconciliation. Do not treat either as a confirmed fix.

## Backup and restore prerequisites

Use a dedicated off-cluster S3-compatible backup target and a separate least-privilege credential. Do not reuse the Terraform state bucket or credentials. Provision the credentials and TLS trust before enabling schedules. The R2 location expects the `velero-r2-credentials` Secret with a `cloud` key in the `velero` namespace. Apply schedule manifests only after their targets and the resource policy are present.

The verified method is [Velero file-system backup](https://velero.io/docs/v1.18/file-system-backup/) with Kopia. Take a backup of a disposable app, confirm the volume data upload, and restore into a fresh namespace. Check the restored file checksum. Talos etcd and database-native backups remain separate.

- [Longhorn on Talos](https://longhorn.io/docs/1.13.0/advanced-resources/os-distro-specific/talos-linux-support/)

## Initial Flux recovery (historical)

While the pod network is degraded, the live source-controller runs on worker-02 and uses the existing LAN resolver at 10.42.0.1. The live kustomize-controller runs on the same worker with a host alias for the source-controller Service and without the optional notification endpoint argument. These are live, temporary workarounds, not a repair of Cilium or CoreDNS. Verify both GHCR artifact retrieval and a fresh GitOps smoke-test apply separately.

The root and Homepage Kustomizations are suspended so the older published OCI bundle cannot overwrite the live Homepage configuration. Before resuming, repair the cross-host network and cluster DNS, publish the reconciled desired configuration (exclude secrets and private docs content), remove the controller overrides, and recheck the source and smoke test. Resume the root and Homepage only after checking the published revision.

Terraform accepts a `longhorn_pilot_disks` map. The production defaults preserve both installed scsi1 disks. Mock tests verify disk placement and reject two workers on the same Proxmox host.

The temporary path fetched and applied OCI revision `main@sha256:73410b1485ed0e90740ebfbb6491339911cdc08442682e071c342c92d7eb0f53` to both smoke-test Kustomizations. Worker-02 still reported only 2 of 6 reachable Cilium endpoints, so storage provisioning remains gated.

## Cross-host network repair

On PVE-03, disabling RX/TX checksum and TCP/generic segmentation and receive offloads on the `nic3` bridge uplink restored Cilium endpoint HTTP in both directions. The rule is saved as a `post-up` hook for `vmbr0`; the original interfaces file was backed up under /root. No reboot or interface reload was used. Measure throughput before expanding this workaround to other links. To roll back, remove the hook and restore the five offload settings to on.

CoreDNS now forwards through the LAN resolver and runs on CP-01 and worker-02, where pods can reach that resolver. Verify with fresh pods on every node. Flux uses cluster DNS again, and the temporary host alias and notification-argument change are gone. Both Flux controllers are still pinned to worker-02 because image pulls on other workers can fail independently of pod DNS. Root and Homepage syncs remain suspended pending publication of a bundle matching live configuration.

## Verified live pilot

- Longhorn 1.13.0 is installed, limited to worker-01 on PVE-02 and worker-02 on PVE-03. Each has a separate 20 GiB VM data disk, verified as `/dev/sdb` before provisioning and mounted as `/dev/sdb1` under `/var/mnt/longhorn`. Both workers have the iSCSI and util-linux extensions and separate physical-host zone labels.
- The disposable claim reached Healthy with one replica on each physical host. The workload moved from worker-02 to worker-01 and the 64 KiB test file's SHA-256 was unchanged.
- Velero 1.18.2 is installed and the pilot agents are healthy on the two storage workers. File-system backup via Kopia is the tested path. The dedicated HTTPS S3 bucket runs on the desktop outside Kubernetes; it is not Terraform state storage. Its local CA and credential files are owner-only under `~/.local/share/velero-pilot-s3/`. The endpoint certificate is short-lived and the desktop is not an offsite copy.
- `longhorn-pilot-fsb` and `longhorn-pilot-fsb-restore` completed. The restore used a new PVC in `storage-restore-verified`; the checksum matched. The earlier CSI-enabled attempt is historical and failed because snapshot CRDs were not installed. CSI and disaster recovery of an entire cluster were not tested.
- The tested Helm releases are live-installed. The Flux definitions are intentionally suspended and not wired into the root; import/reconcile ownership separately. Review any local tfvars overrides and reject plans that remove or replace either storage disk.

## Default storage and daily backups

`longhorn-pilot` is the default StorageClass for new, unspecified claims. Existing claims remain unchanged. Its reclaim policy is Retain.

Velero's `longhorn-daily` schedule runs at 09:30 UTC (2:30 a.m. Idaho standard time) with 14-day retention. Its resource policy backs up files on mounted, bound Longhorn claims and skips other volume types; the schedule excludes Kubernetes/system storage namespaces, the restore test namespace, and Secret objects. Unmounted claims are not protected by this filesystem method. The first manual run of the same template completed, including 65,536 bytes from the test claim. The S3 target is on the desktop, not offsite.

## Cloudflare R2 offsite copy

The independent `longhorn-r2-daily` schedule runs at 10:00 UTC with 30-day retention, in addition to the desktop copy. It uses the private `sinless-velero-offsite` bucket, prefix `k8s-prod`, and a token scoped to that bucket only. No Terraform credentials or state bucket are used. The R2 credential is versioned only as SOPS ciphertext in [velero-r2-credentials.sops.yaml](../../kubernetes/namespaces/velero/velero/velero-r2-credentials.sops.yaml), with age and GPG recipients. The secret is excluded from the published Flux OCI bundle and is applied separately. An encrypted recovery copy also exists on the desktop. Both schedules exclude restore-test namespaces and Kubernetes Secret objects. The on-demand R2 backup and fresh-volume restore completed, and the restored file checksum matched.


To restore the Secret from a trusted workstation with a SOPS decryption key:

```bash
set -o pipefail
sops decrypt kubernetes/namespaces/velero/velero/velero-r2-credentials.sops.yaml |
  kubectl --context admin@k8s-prod apply --server-side -f -
```
