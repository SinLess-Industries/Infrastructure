# Public docs Cloudflare Tunnel

Two outbound connectors, using the existing dedicated tunnel for
`docs.sinlessindustries.com`. Cloudflare's remotely managed ingress maps
that hostname to `http://public-docs.management.svc.cluster.local:8080`;
a catch-all returns 404. No private gateway or other hostname is routed.
The credential is encrypted with SOPS and decrypted by Flux into the
networking namespace. There is no inbound Service for the connectors.
