# Cloudflare DNS drift
VM 254 (prometheus-02) runs this check daily at 09:15 UTC, plus up to five
minutes of jitter. It reads a single immutable revision of Infrastructure
main, compares all four zones with Cloudflare via a DNS Read-only token,
and never writes to Git, DNS, or Terraform state.

From ansible/ with an authorized VM 254 admin connection:
```sh
ansible-playbook -i inventory/homelab/prometheus.yaml playbooks/prometheus.yaml \
  --limit prometheus-02 -e prometheus_action=dns_drift
```
Use host-key verification. Ansible decrypts drift-read.sops.yaml locally and
installs the token in a root-owned file readable only by the checker group.
The task validates the config with promtool and reloads, not restarts,
Prometheus. Later deployments on VM 254 preserve the scrape automatically.

Keep records.tf in its documented literal resource-block format: simple
values, one attribute per line, and inline boolean settings. Unsupported
syntax fails the check instead of treating records as absent. Cloudflare-owned
read-only records are counted separately. Unmanaged ACME challenge TXT records
are ignored. Metrics include record name, type, change kind, and fingerprint,
not record contents.

Grafana routes drift and checker availability alerts to Discord-Homelab.
Use journalctl -u cloudflare-dns-drift to troubleshoot. Compare the reported
record using Cloudflare and the committed Terraform before deciding which
side is correct. Do not auto-apply. If rollback is needed, disable the timer
and metrics service, remove the cloudflare-dns-drift scrape job and its
cluster rewrite from the VM 254 config, validate with promtool, and reload.
