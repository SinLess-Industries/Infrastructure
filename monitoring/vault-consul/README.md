# Vault and Consul monitoring

Off-cluster Prometheus runs a localhost-only, credential-free HTTPS probe
every 30 seconds. It checks the three Vault and Consul peers on PVE-01,
PVE-03, and PVE-04 against the pinned internal CA. Prometheus remote-writes
to Grafana Cloud; the dashboard is `vault-consul-homelab`.

Install the probe at `/usr/local/libexec/vault-consul-probe.py`, the unit in
`/etc/systemd/system/`, and the public CA at
`/etc/prometheus/vault-consul-ca.crt`. Add the provided scrape entry under
`scrape_configs`, run `promtool check config`, and reload Prometheus.
No management tokens should be added to these probes.

The Grafana rule group sends loss of a leader and missing telemetry to
Discord-Homelab-Critical; degraded redundancy goes to Discord-Homelab.
Vault healthy standby states are not reported as failures. If telemetry
disappears, the dedicated telemetry rule fires instead of reporting both
clusters as down. This is service-health monitoring, not a backup restore
test or a check of the separate Kubernetes credential issuer.
