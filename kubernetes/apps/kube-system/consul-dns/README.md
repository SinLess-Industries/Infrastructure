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

`talos-services.json` is the allowlist. The `consul-catalog-sync` CronJob in
`consul-discovery` refreshes the records every two minutes. It reads only named
Services plus EndpointSlices in the Qdrant namespace. It logs into Vault with
a short-lived Kubernetes token, then gets a short-lived Consul token authorized
to write only the 14 approved service names. No management token is stored in
Kubernetes. Both APIs use verified TLS.

Standard Services use ClusterIPs; the two Qdrant records use the single ready
headless endpoint and are withdrawn if no endpoint is ready. If adding or
removing an allowed service, coordinate the Git inventory, namespace RBAC,
and exact-name Consul write and DNS policies. Removed inventory entries are
not implicitly deregistered. The manual registration script is for recovery
or planned inventory updates only.

Existing access controls are unchanged. These names are for Kubernetes clients;
they do not create LAN or public routes. If the job fails, check its pod logs,
Vault's Consul engine, and reachability to each Consul server.
