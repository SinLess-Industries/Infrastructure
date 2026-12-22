# Cloudflare Tunnel on RKE2

A remotely managed tunnel named **sinless-rke2-prod** was created for the RKE2
production cluster. The two replicas run on separate workers. The Kubernetes
manifest is `Kubernetes/bootstrap/rke2-prod/cloudflare-tunnel.yaml`.
The connector credential stays encrypted at rest on the deployment controller
and is loaded into the namespace's Kubernetes Secret, never into Git.

Four active zones are visible on this Cloudflare account:

- aerealith.com
- endless-codex.com
- mobiusinfernium.com
- sinlessindustries.com

The tunnel serves only `homepage.sinlessindustries.com` through the internal,
rate-limiting Homepage gateway; all unmatched names return HTTP 404. Homepage
2.10.0 enforces native password login over the public HTTPS route. Anonymous
dashboard and service API requests were denied, and an authenticated session
was verified. The old Homepage Access app was removed without changing shared
Access policies. Other services have no tunnel route.

Both offline legacy tunnels (SinLess Homelab and sinless-homelab-public-docs)
were deleted on request. Only the Homepage CNAME was moved to the new tunnel. Docs and UniFi still
reference the retired tunnels. All other DNS records, including mail and
existing site origins, are unchanged.

For each new or migrated route, verify the origin and hostname, apply an
explicit ingress rule, then create or change only the approved DNS record and
check the public edge response. Do not publish management interfaces or
private apps by wildcard.

## Planned dashboard UI hostnames

Public browser names use `sinlessindustries.com`. A public DNS name does not
mean anonymous access. Homepage is already live; the following UI names are
staged only, without DNS or tunnel publication:

- grafana.sinlessindustries.com
- prometheus.sinlessindustries.com
- alert-manager.sinlessindustries.com
- kiali.sinlessindustries.com
- opencost.sinlessindustries.com
- garage.sinlessindustries.com (web UI only; not the S3 API)
- n8n.sinlessindustries.com

Verify authentication, the target Service, and TLS or ingress coverage for
each UI before publishing. Leave Proxmox, Longhorn, Loki, Tempo, Mimir and
storage APIs private. Old policy/gateway and legacy route entries are not
authorization to publish them.
