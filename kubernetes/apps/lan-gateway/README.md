# Private HTTPS gateway

MetalLB layer 2 advertises only 10.42.0.247, outside the UniFi DHCP range
(10.42.0.6–10.42.0.239). The Talos API VIP remains 10.42.0.246. Istio
serves one HTTPS listener with same-namespace routes and a LAN source range.
Cilium stays the CNI; no Ambient enrollment or second ingress controller.

For this smoke test, cert-manager issues a private CA and a certificate
for gateway-check.home.sinlessindustries.com. No public DNS, ACME,
Cloudflare Tunnel, or global desktop trust changes are required. Export
only the public CA certificate, then verify the endpoint:

```bash
kubectl --context admin@k8s-prod -n lan-gateway get secret gateway-check-tls \
  -o jsonpath='{.data.ca\.crt}' | base64 -d > k8s-lan-gateway-ca.pem
curl --cacert k8s-lan-gateway-ca.pem \
  --resolve gateway-check.home.sinlessindustries.com:443:10.42.0.247 \
  https://gateway-check.home.sinlessindustries.com/
```

The root private key exists only in Kubernetes. Establish a private backup
and rotation plan before making apps depend on this CA.
