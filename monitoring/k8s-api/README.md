# Off-cluster Kubernetes API monitoring

VM 257 and VM 254 scrape a loopback helper every 30 seconds. It checks the
shared endpoint and both proxies with authenticated TLS /readyz and exports
expiry timestamps for the collector certificate and the two proxy
certificates. Grafana Cloud deduplicates Prometheus HA samples. Only scoped
client credentials are needed; no Kubernetes secrets can be read.

The Grafana Homelab folder has a Kubernetes API health evaluation group:
- Kubernetes shared API unavailable: critical Discord, after 1 minute.
- Kubernetes API proxy unavailable: Homelab Discord, after 1 minute.
- Kubernetes API probe certificate expires within 7 days: Homelab Discord.

Deploy the helper with install.sh using a private staging directory with
ca.crt, probe.pem, probe.py, and the systemd unit. The installer validates
the full live config with promtool and reloads Prometheus. Recalculate the
two proxy expiry timestamps when their certificates are renewed, using
openssl x509 -noout -enddate and date -d, and update
/etc/k8s-api-monitor/proxy-expiry on both collectors (format: name, then
Unix seconds, separated by a space). The collector expiry is measured
directly from its live credential. Never commit certificate private keys.
