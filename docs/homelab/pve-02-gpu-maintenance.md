# PVE-02 single-GPU passthrough maintenance plan

Plan only. Do not execute during a normal work session. The NixOS desktop's
only GPU is a 12 GiB RTX 3060 (not a 3070) with two active monitors. The
isolated IOMMU group contains GPU `0000:0b:00.0` and HDMI audio
`0000:0b:00.1`. PVE-02 currently runs under direct QEMU
(`proxmox-desktop`, Q35), not a libvirt domain. Do not redefine the VM,
change its bridge, or touch its disks for this test.

## Go/no-go

- Set aside a maintenance window and arrange physical recovery access.
  Verify a second LAN device can log into the **NixOS desktop**, get admin
  access, and reach the existing QEMU management path without the desktop
  graphical session. The SSH service listens, but end-to-end login hasn't
  been tested; Tailscale is not signed in. Do not open router ports.
- Confirm PVE-01 and PVE-03 are healthy and Proxmox has quorum. Verify
  Kubernetes control planes `cp-01` and `cp-03` are Ready, and both are
  healthy voting etcd members. Those are the two votes remaining during
  the outage. Stop if either is unavailable.
- Check lower-layer and Kubernetes workloads for single replicas,
  local volumes, and disruption budgets. PVE-02 hosts VM 241 (cp-02)
  and workers 243 and 245. Losing both workers leaves only one worker;
  expect some workloads to be unavailable even if etcd keeps quorum.
  Verify required backups and an etcd snapshot before shutting down.
- Save the exact current QEMU launch and restart procedure privately,
  including bridge, disks by stable ID, firmware and virtual console.
  Prepare a separate, manually launched VFIO variant. Do not replace the
  working default or make the GPU binding persistent. Verify host admin
  permissions, access to the VFIO group, and the rollback path first.

## Test during the window

1. Cordon and safely drain the two worker nodes where their workloads
   allow it. Don't force eviction, discard local data, or remove any
   etcd member. Shut down the three Talos guests cleanly, then shut down
   PVE-02. Verify the original QEMU process has exited.
2. From the independent admin session, stop the desktop graphical session
   and verify host GPU consumers have released the device. Bind the GPU
   and HDMI audio functions temporarily to VFIO. Expect the desktop monitors
   to go dark. Start the Q35 VFIO variant with the existing virtual console,
   bridge and disks unchanged. Never start both QEMU variants concurrently.
3. Verify the Proxmox dashboard and quorum, then PCI visibility inside
   PVE-02. Verify the supported guest driver can report GPU identity and
   VRAM, if the intent is for PVE-02 itself to consume the GPU. If a Talos
   VM is the ultimate consumer, nested PCI assignment, virtual IOMMU and
   driver support require a separate test; first-hop success doesn't prove
   that path works.
4. Start cp-02 and verify all three etcd voters and the Kubernetes API.
   Start both workers, verify Ready status, then uncordon them and check
   affected workloads. Desktop GPU metrics are expected to stop while the
   GPU belongs to PVE-02; relabel or relocate collection only after it works.

## Rollback

If the VFIO variant does not boot, loses network or disks, or the GPU cannot
be validated, stop it cleanly, release both functions from VFIO, and restore
the host drivers and graphical session. If the GPU does not reset or the
display does not return, use the tested independent management or physical
recovery path to reboot the desktop into its unchanged configuration.
Start the original GPU-free PVE-02 launcher, restore the Talos VMs, and
verify both quorums, node readiness, and desktop display. Never remove a
cluster node or change quorum votes to recover this test.
