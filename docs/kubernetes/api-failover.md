# Production API failover drill
Tested 2026-12-12 at 21:33–21:35 UTC. Shared API: `10.42.0.246:6443`.
All three etcd members were healthy before the test, with cp-02 leading.
A local age-encrypted etcd snapshot was taken before rebooting only
`talos-prod-cp-01` (VM 240 on PVE-03).

The VIP moved to cp-03. All 66 sampled VIP readiness requests passed;
cp-01 was unavailable in 56 samples. Both standby APIs kept responding.
Homepage and the public docs returned HTTP 200 while cp-01 was down.
After reboot all six nodes were Ready, all three etcd members caught up,
each direct API passed readiness, and all 40 active Flux syncs were Ready.
The Consul catalog and Vault issuer jobs also completed successfully.

This proves a graceful handoff, not failover from a live but unhealthy
API. Earlier, cp-01 retained the VIP during etcd timeouts while cp-02 and
cp-03 continued serving. Its etcd log recorded reads taking up to roughly
20 seconds. PVE-03 reports the VM's backing device as rotational and it
briefly averaged 21–33 ms for reads and writes during the drill; that does
not establish the original cause. The next resilience change is a
redundant API frontend that routes on authenticated HTTPS readiness,
not merely an open TCP port. Validate stalled-backend behavior in
staging before changing the production endpoint.
