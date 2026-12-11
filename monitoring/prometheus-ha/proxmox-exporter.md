# Redundant Proxmox exporter

The original exporter remains on PVE-01 (CT 104). PVE-04 runs
prometheus-pve-exporter 3.9.0 and the capacity exporter in Prometheus VM 254.
Both are systemd services, run as an unprivileged user, and bind to loopback.
They use a dedicated privilege-separated PVEAuditor API token, stored
only in the VM's protected configuration. No token is tracked in Git.

The PVE-04 collector uses the local exporters. Its cluster scrape targets
the PVE-04 API and verifies the Proxmox cluster CA. The capacity exporter
prefers PVE-04 and can query PVE-03 or PVE-02 if necessary. Existing Grafana
metric labels are preserved so Prometheus HA deduplication still works.

This removes the dependency on the original exporter for cluster metrics.
Per-node scrapes and host-local disk exporters remain unavailable when
their specific host is down. The two collectors use their respective
exporters; if the active collector's exporter fails alone, Grafana's
collector HA election does not automatically switch on that scrape failure.
