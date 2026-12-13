# Public docs Cloudflare Tunnel

Two outbound connectors, using the existing dedicated tunnel for
`docs.sinlessindustries.com`. Cloudflare's remotely managed ingress maps
that hostname to `http://public-docs.management.svc.cluster.local:8080`;
`unifi.sinlessindustries.com` maps directly to the UniFi server at
`https://10.42.0.12:11443`. The tunnel verifies the server certificate
using `originServerName: unifi.local` and the mounted `unifi-ca` certificate.
Do not rewrite the incoming Host header: UniFi's WebSocket origin check
requires it to match the browser hostname. A catch-all returns 404.
UniFi sign-in and MFA remain enforced independently of the tunnel.
The credential is encrypted with SOPS and decrypted by Flux into the
networking namespace. There is no inbound Service for the connectors.
