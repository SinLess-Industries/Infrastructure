# Private Consul DNS for Talos

Only the `consul.` zone is forwarded to the three external Consul servers
on TCP and UDP 8600. Existing Kubernetes and Internet DNS rules are kept
in the same Corefile. Flux owns the Corefile; include base CoreDNS changes
in this file when upgrading Talos.

The server firewalls admit the six Talos node addresses and the Talos
pod subnet for DNS, not the rest of the LAN. Each Consul server has a
dedicated, persisted read-only `dns` ACL token. Default/anonymous ACLs
are unchanged. The policy permits only the Consul and homelab-prometheus
service names; add each new service to the policy explicitly. DNS does
not bypass application authentication or grant access to new ports.

The initial registered service is `homelab-prometheus.service.consul`,
10.42.0.20 port 9090, with an HTTP readiness check. No Kubernetes Services
are bulk registered. Cilium, Istio, and public routing are unchanged.

For rollback, remove just the `consul:53` block and reconcile Flux.
Do not delete the CoreDNS ConfigMap. Then close DNS on the Consul VMs
and remove the pilot registration if no other clients depend on it.

## Talos application catalog

`talos-services.json` lists the application and monitoring endpoints
published as private Consul names. Run
`bash kubernetes/apps/kube-system/consul-dns/register-talos-services.sh`
from an authorized checkout to update the records and DNS ACL from the
live Kubernetes endpoints. It uses the existing SOPS management
credential and does not mint new credentials or widen reachability.

Records use ClusterIP for standard Services and the single ready pod IP
for the headless Qdrant service. Re-run after Service recreation or
Qdrant pod replacement; this is an explicit inventory sync, not a
continuous controller. These endpoints are intended for Kubernetes
clients and do not create LAN or public routes. Existing authentication
and NetworkPolicies still apply. Controller webhooks, storage internals,
and test endpoints are not published.
