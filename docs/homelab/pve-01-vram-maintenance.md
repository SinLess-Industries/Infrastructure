# PVE-01 GTX 750 Ti VRAM maintenance plan

The GTX 750 Ti (PCI ID 10de:1380) is PVE-01's boot display. PVE-01
runs Proxmox 9.2.5, kernel 7.0.14-6-pve, with `nomodeset`. The console
uses simpledrm; there is no bound NVIDIA driver or usable VRAM interface.
The Grafana card's missing values are expected until host telemetry exists.

## Preflight and validation

1. Schedule this separately from the PVE-02 GPU cutover. Confirm PVE-02
   and PVE-03 are quorate and the surviving Talos control planes are
   healthy. Verify physical access to PVE-01 and working remote admin access.
   Preserve the current boot entry and console configuration.
2. Test a packaged proprietary driver branch listing PCI ID 1380, for
   example NVIDIA's 580 series, against the **exact** PVE kernel and matching
   headers on a non-production build system. Do not install the open kernel
   module on Maxwell. Headers are available, but the host's configured APT
   sources offer no NVIDIA driver candidate. Do not assume a branch that
   supports the card compiles against kernel 7.0.14, and do not switch to an
   older production kernel solely to populate a Grafana card.
3. Verify Secure Boot status and how the kernel module would be signed.
   Keep the existing boot entry as the fallback. Test driver binding during
   the maintenance window; do not override the active boot framebuffer from a
   session that depends on it. Check local console, network, and both cluster
   quorums after any reboot.
4. Once the host can report both `memory.used` and `memory.total` from
   `nvidia-smi`, connect a collector to the monitoring pipeline using
   `host="pve-01"`. Verify both live byte metrics in Grafana Cloud before
   closing the work. Do not synthesize either reading.

## Rollback

If the module fails to build or load, abort before changing the production
boot entry. If the console or host becomes unstable, use the original boot
entry with `nomodeset` and undo only the new driver configuration. Verify
PVE-01 management, guests, and quorum before proceeding with another host.
