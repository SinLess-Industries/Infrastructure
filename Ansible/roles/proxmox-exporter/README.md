# Proxmox | Prometheus exporter

Opt in only after the management endpoint has a trusted certificate and the production scrape sources are known. The exporter runs per node as an unprivileged system account on loopback; a separate unprivileged HAProxy instance listens only on that node's checked management address. The default HAProxy service is not used. Incoming requests cannot supply a backend target, module, or collector flags: only fixed paths are permitted and their upstream URIs and query parameters are replaced completely.

## Required inputs

- Set `proxmox_exporter_enabled: true` only when ready to preview/apply this phase.
- Set `proxmox_exporter_allowed_scraper_cidrs` to the actual private source CIDRs observed at the management interface (include any production egress NAT). Avoid granting the whole management subnet. Mirror this same allowlist in the Proxmox host firewall for TCP 9221. Do not port-forward or proxy this endpoint from the Internet.
- Set `proxmox_exporter_user` and `proxmox_exporter_token_name` to a dedicated account and token. Explicitly authorize a **privilege-separated** token and grant `PVEAuditor` at `/` to both the account and token; do not give either an administrator role. The role does not create, grant, or revoke accounts, tokens, or ACLs.
- Supply `proxmox_exporter_token_value` via the controller's decrypted, ephemeral `PVE_EXPORTER_TOKEN_VALUE` environment or approved encrypted vars provider. A per-node inventory override can use a different credential. No literal tokens in tracked vars, command-line arguments, or logs. The remote credential is root-owned and only readable by the exporter group.
- Keep API TLS validation enabled. Use a trusted certificate for the node's inventory FQDN; a private CA can use `proxmox_exporter_remote_ca_bundle`. The API hostname must resolve to the node's expected management IP. Ensure it remains resolvable through a local hosts entry or loopback resolver because the backend's systemd IP policy only permits loopback and that management IP.

Preview mode validates selected inputs and host prerequisites but does not install packages, copy credentials, or start services. The hash lock uses official PyPI wheels for Debian 13 Proxmox VE 9 on amd64 with CPython 3.13. Roll out one host at a time.

## Production Prometheus targets

Set `metrics_path: /pve/node` for each node's management endpoint on TCP 9221. The private listener translates that to upstream `cluster=0&node=1`. Configure one separate job with `metrics_path: /pve/cluster` pointing to `proxmox_exporter_cluster_scrape_node` (default pve-03), translated to `cluster=1&node=0`. Do not repeat the cluster job for all three nodes. Node scrapes should use a stable label for the inventory hostname; cluster labels should stay stable if the anchor changes. Use a 15-second scrape timeout. These endpoints carry private metrics over HTTP on the allowlisted management path; no API credential is sent to Prometheus.

Validate deployments with a permitted source, a denied source, and a request containing a different `target`: the listener must always call the node's approved HTTPS API address. Keep the listener and exporter logs local and do not publish their endpoints externally.
