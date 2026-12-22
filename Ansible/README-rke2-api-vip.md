# Private RKE2 API VIP

All three control-plane VMs run HAProxy and Keepalived. Keepalived moves
`10.42.0.246` between healthy control-plane VMs. HAProxy uses TCP TLS
passthrough on the private VIP. Clients use port `6443` for the API and
`9345` for RKE2 registration. VIP-only nftables rules send those connections
to HAProxy's local listeners on `7443` and `19345`. HAProxy forwards to the
nodes' real addresses on `6443` and `9345`. RKE2's native listeners and
direct backend traffic are untouched.
No separate proxy VMs are required.

Reserve the VIP outside DHCP and verify no conflicting address or VRRP ID
(46). Permit unicast IP protocol 112 among the three control-plane NICs.
Check Proxmox anti-spoofing permits all three to own the VIP. Restrict the
frontend ports to authorized private clients; keep the backend ports on
the trusted cluster network. Neither listener should be published.

Set `rke2_api_vip_reservation_verified=true` before the reviewed
Ansible apply. The first server starts locally; every later node joins
through the VIP, with authenticated API and TLS verification before joins.
Point admin kubeconfigs to `https://10.42.0.246:6443` and retain their CA.
HAProxy uses TCP backend checks; a live port alone is not proof of API
readiness. Keepalived also checks authenticated local RKE2 readiness.
After all three etcd members become healthy, verify that both VIP ports
remain reachable when one control-plane VM goes offline and then recovers.
