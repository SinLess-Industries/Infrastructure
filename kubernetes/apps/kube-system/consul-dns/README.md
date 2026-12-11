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
