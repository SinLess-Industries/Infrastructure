# Proxmox | Time Synchronization

Explicit maintenance phase, not part of the read-only audit. Run one node at
a time with quorum checks before advancing. Do not use this role to change
workstation or guest clocks.

- `proxmox_time_timezone` is `Etc/UTC`.
- `proxmox_time_servers` is the editable list of authorized direct stratum-1
  server names. The defaults are NIST Boulder, Fort Collins, and Gaithersburg;
  no pool names, DHCP-provided sources, local fallback, or clock stepping.
- A single read-only measurement from `pve-03` returned synchronized stratum-1
  answers from all three, with RTTs of approximately 20, 20, and 63 ms
  respectively. These are sample measurements, not a guarantee of route
  quality from every node. Check reachability again during rollout and
  replace a source only with an approved public stratum-1 provider.
- Check mode reports package, config, and timezone changes. It does not
  restart Chrony or set the timezone. Apply validates the rendered Chrony
  syntax, backs up and replaces its config, verifies the selected upstream
  is stratum 1 and the local clock is synchronized at stratum 2, then sets
  UTC. On an apply failure after replacement it restores the preserved config
  on disk when available and stops the rollout. Inspect the prior policy before
  restarting Chrony manually; it may allow a clock step.
- Chrony uses outbound UDP/123, conservative 64-second minimum polling,
  and no `iburst` or UDP listener. Public NIST NTP is not an authenticated
  time source; do not expose NTP client traffic through untrusted peers.

Sources: [NIST server list and polling policy](https://tf.nist.gov/tf-cgi/servers.cgi),
[NIST Internet Time Service](https://www.nist.gov/pml/time-and-frequency-division/time-distribution/internet-time-service-its),
[Chrony configuration](https://chrony-project.org/doc/latest/chrony.conf.html).
