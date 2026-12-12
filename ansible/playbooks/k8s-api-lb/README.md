# Production Kubernetes API frontend

HAProxy on the two existing LAN DNS VMs (PVE-03 and PVE-04) checks all
three Talos API servers with authenticated HTTPS GET /readyz and verifies
the backend certificate. Client TLS is passed through. The ingress
source is limited to 10.42.0.0/24. DNS configuration and Talos's native
VIP 10.42.0.246 are unchanged.

Use the explicit production context to install probe-rbac.yaml. Issue one
short-lived client certificate for each of the two usernames in that file
with Kubernetes signer kubernetes.io/kube-apiserver-client, usage client
auth, and a 30-day lifetime. Do not mint a privileged identity. Keep the
private PEMs outside Git; deployment expects api_lb_material directories
api-lb-01 and api-lb-02 with ca.crt and probe.pem (certificate and its key).
Each account must get 200 from /readyz and 403 from /api/v1/nodes.
After rotating credentials run with api_lb_reload=true and verify all
three backend checks on both proxies. Reissue before expiry.

Run the playbook first with its default (no floating IP), verify both
frontends individually, then check 10.42.0.5 is unassigned and outside
DHCP before running with api_lb_enable_vip=true. Verify Keepalived elects
one owner, stop only the owner's Keepalived for a brief test, then restart
it. Never stop DNS. Existing clients may use the native VIP as rollback.
As the kube-apiserver certificates already cover DNS SAN kubernetes,
clients using the new IP must set TLS server name kubernetes and keep
the existing cluster CA. Do not disable TLS verification.

## Using the verified endpoint

The NixOS desktop has a separate context, `admin@k8s-prod-ha`:

    kubectl --context admin@k8s-prod-ha get nodes

The original context remains available for rollback. The desktop now
defaults to `admin@k8s-prod-ha`. Talos and Cilium use the new endpoint,
as do Vault TokenReview and the Kubernetes credentials engine. Consul
prefers the in-cluster service and uses the HA endpoint as first fallback.
The service-account issuer and audience remain tied to the original VIP
identity; this is intentional and not a transport dependency. Both API
addresses are included in the certificates. Do not remove the original
VIP without a separate rollback review.

The live proxy handoff from .253 to .254 passed all 15 readiness checks
and both DNS servers kept answering.
