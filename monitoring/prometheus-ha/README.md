# Off-cluster Prometheus HA

- PVE-01: existing CT 105, 10.42.0.20, replica `pve01`.
- PVE-04: Debian VM 254, 10.42.0.252, replica `pve04`, local UI bound
  to loopback. Both services start at boot and have independent local TSDBs.
- Both collectors scrape the same targets and run their own Vault/Consul
  probes. Exporter source allowlists admit only the original sources plus
  the replica IP. Legacy MySQL and Minecraft targets were already down.
- The existing `origin_prometheus` is retained as a **pair** identifier to
  preserve current selectors. Shared targets use `cluster=homelab-offcluster-prometheus`
  and distinct `__replica__` labels for cloud deduplication.
- A separate remote-write queue forwards only the heartbeat and build info
  for each replica, using isolated cluster labels to prevent HA suppression.
  Never mix different HA cluster labels in one remote-write queue.
- Grafana alerts warn if one heartbeat disappears and page if both disappear.
  Grafana Cloud is the shared query endpoint; local Prometheus histories
  are not merged. The pre-HA primary config was saved on CT 105.

The current PVE exporter CT (104) and security aggregation endpoint still run
on PVE-01. An outage of the entire physical host can take those sources down
even though the collector survives. A LAN/WAN outage can also block remote write.

Use `build-replica-config.py source.yml destination.yml pve01|pve04` on
the pre-HA configuration, validate using `promtool check config`, and
roll out one collector at a time. Keep the remote-write credential out of Git.
