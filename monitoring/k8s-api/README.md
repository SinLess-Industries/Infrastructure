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

## Scheduled certificate renewal

The daily recovery task checks all four live certificates and rotates any
with seven days or less remaining. It does not reuse a private key. The
standby and owner are updated serially, after checking the peer and the
shared API. The primary collector uses pinned SSH and the replica uses
the PVE-04 guest agent for VM 254; the replica key stays inside the guest.
The renew script uses the existing desktop cluster-admin credentials for
CSR approval; the issued credentials remain readiness-only.

- `renew-ssh.sh check` reports loaded certificates without changing them.
- `renew-ssh.sh renew` renews due certificates on the proxies and primary
  collector. `force proxy-02` is an explicit single-host test.
- `rotate-on-host.sh` checks the certificate and key, reloads the target
  service, verifies its health, and rolls back that host on failure.
- After a proxy renewal, derive both expiry timestamps from the installed
  certificates and update `proxy-expiry` on both collectors.

These paths were tested by renewing all four credentials on December 12.

The same collectors check staging at 10.42.0.4:6443 using its public CA
certificate, installed as /etc/k8s-api-monitor/staging-ca.crt (root:nogroup,
0640). A verified TLS connection and the expected HTTP 401 on /readyz count
as reachable; this is not an authenticated readiness check. Production
retains its authenticated readiness check and separate critical route.
