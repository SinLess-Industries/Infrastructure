# Istio production application ingress

Homepage traffic follows Cloudflare → the existing Cloudflare Tunnel → the private Istio application gateway → mesh mTLS → Homepage authentication/presentation proxy → mesh mTLS → Homepage backend. Cloudflare still terminates public HTTPS. The private gateway service is ClusterIP only. Homepage redirects anonymous requests to sign-in, keeps its login CSS and rate limiting, and blocks the MCP path. Do not bypass the authentication proxy.

The tunnel rule for Homepage uses `http://istio-application-gateway.istio-system.svc.cluster.local:80` and preserves the public Homepage Host header. Grafana's existing origin and the catch-all are unchanged. The Cloudflare-managed configuration is not applied by Flux. When restoring it, change only the Homepage ingress rule and verify the live tunnel version and public login response before tightening the Homepage edge transport.

Istio CNI chains into the existing Cilium conflist; it does not replace the RKE2 CNI. Keep Istio CNI Ready before enabling injection in restricted namespaces. The Homepage internal Service is opaque TCP so its auth proxy can preserve the public HTTP Host header while Envoy still selects the internal upstream and negotiates mTLS.

Production gates before enrolling another app: verify ingress and authenticated success, enforce workload-scoped policies and check plaintext rejection, retain a rollback path, then remove bypasses. Do not apply a mesh-wide STRICT policy before every affected client has been migrated. Kubernetes API, CNI, DNS and storage infrastructure are not routed through this application gateway. Validate node and infrastructure-level failure recovery during an approved maintenance window.
