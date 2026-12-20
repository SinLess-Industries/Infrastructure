# Networking

The namespace root registers suspended Flux Kustomizations for cert-manager, ExternalDNS, Cloudflare Tunnel, and shared config. cert-manager uses the centralized OCI source and its supported CRD setting. ExternalDNS waits for Istio base; shared DNS config waits for ExternalDNS, and the separate cert-manager config waits for cert-manager; Cloudflare Tunnel waits for networking config and Istio ingress.

Before enabling, make the matching ExternalDNS DNSEndpoint CRD and Prometheus Operator monitoring CRDs available, and provide the Cloudflare credentials and tunnel Secrets via SOPS. Review chart compatibility and the scope of DNS changes first. No workload was enabled by this reorganization.
