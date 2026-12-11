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

## Exporter-only failover

For cluster and node scrapes on PVE-01, Prometheus uses a loopback proxy on
`127.0.0.1:19421`. It prefers CT 104's exporter and retries the request on
the PVE-04 replica over mutually authenticated TLS when the primary fails.
The backup listener allows only the primary collector IP and approved
Proxmox targets. It rewrites cluster scrapes to use the PVE-04 API.
The PVE-04 collector continues to scrape its local exporter directly.

The proxy handles only the `/pve` endpoint; capacity and host-local disk
scrapes are separate and not automatically rerouted by this proxy.
Replace the service example's ROLE with `primary` or `backup`.
Provision matching TLS certificates in `/etc/pve-exporter-failover`;
private keys are not committed. Roll back the primary by restoring
`/etc/prometheus/prometheus.yml.before-pve-fallback` and reloading Prometheus.
