# Production Homepage observability rollout

## Verified December 20, 2026

- Homepage opens service cards; bookmark groups, including Tools, start collapsed.
- Tools contains Desktop Commander. Homepage can reach the three approved Proxmox HTTPS endpoints; authenticated cluster-resource requests returned 200 for each.
- Proxmox card credentials are privilege-separated, read-only, and expire after 90 days. The local SOPS manifest is `Kubernetes/apps/platform/operations/homepage/secrets/homepage-proxmox-widget.sops.yaml`. Apply with SOPS decryption piped directly to kubectl using the production context; never print or write plaintext to disk. Flux is not currently configured to decrypt this file. The Homepage bootstrap patch injects it using Secret references, and the separate egress NetworkPolicy allows only TCP 8006 to the three specific hosts.
- Grafana, Prometheus, Loki, Mimir, Pyroscope, and Tempo have suspended repository definitions, not running production backends.
- The old routes reference a shared Istio edge that is not deployed. Do not publish unused routes or expose unauthenticated metrics, logs, traces, and profiling endpoints.
- Legacy PVC specifications reference the absent `longhorn` StorageClass. Prometheus requests 100 GiB per configured claim and Alertmanager requests 10 GiB per claim; Mimir has more claims. One worker has a small schedulable Longhorn disk. TrueNAS NFS is available, but is not a substitute for local/block storage for Prometheus TSDB.

## Rollout order

1. Select independently backed dedicated worker storage and revise the monitoring block volume sizes and retention. Use released chart versions compatible with the running Kubernetes version. Dry-run the pinned chart/CRD install and resource requests.
2. Bring up Prometheus and Grafana internally. Keep anonymous Grafana disabled. Prove Prometheus readiness and a successful query and verify Grafana datasource health.
3. Verify an object store and separate least-privilege per-service credentials for Loki, Mimir, Pyroscope, and Tempo; encrypt secrets with SOPS. Validate each service internally with an ingestion and query test before configuring external access.
4. Prefer Grafana Explore / datasource links for Loki, Mimir, Tempo and Pyroscope. If standalone routes are required, put them behind verified access control, deny anonymous requests, and expose only required read routes; keep ingestion and administrative APIs internal.
5. Wire a native Prometheus service widget and backend-specific read-only Custom API widgets where no native widget exists. Use internal addresses, narrow Homepage egress, and secret references. Verify the links and widget responses before enabling each card.

## Publication scope and route map

Only Grafana is approved for public DNS and a Tunnel application route. Public
reachability does not enable anonymous dashboards, self-registration, or
anonymous API access. Treat the old external DNS/VirtualService manifests as
legacy, not as a source to reconcile automatically.

| Service | Intended browser address | Origin / prerequisite |
| --- | --- | --- |
| Grafana | https://grafana.sinlessindustries.com/ | Grafana ClusterIP, port 80; signed-in access |
| Longhorn | https://longhorn.local.sinlessindustries.com/ | Existing longhorn-system/longhorn-frontend:80; require admin access control |
| Garage | https://garage.local.sinlessindustries.com/ui/ | data-services/garage-ui:3909; not deployed |
| Prometheus | https://prometheus.local.sinlessindustries.com/ | monitoring/kube-prometheus-stack-prometheus:9090; operator, storage and retention pending |
| Alertmanager | https://alert-manager.local.sinlessindustries.com/ | monitoring/kube-prometheus-stack-alertmanager:9093; operator and storage pending |
| OpenCost | https://opencost.local.sinlessindustries.com/ | Verify UI service and Prometheus dependency after install |
| Kiali | https://kiali.local.sinlessindustries.com/kiali | monitoring/kiali:20001; verify authentication and Prometheus after install |
| Loki | Private Grafana datasource | monitoring/loki-gateway:80 after deployment and readiness; no raw ingress |
| Tempo | Private Grafana datasource | monitoring/tempo-query-frontend:3100 after deployment and readiness; no raw ingress |
| Mimir | Private Grafana datasource | monitoring/mimir-nginx:80, Prometheus path; no raw ingress |
| Pyroscope | Private Grafana datasource | monitoring/pyroscope:4040 after deployment and readiness; no raw ingress |
| n8n | https://n8n.local.sinlessindustries.com/ | automation/n8n:80; storage, database/credential requirements, and access control pending |

Do not attach the private routes to the public Tunnel. The existing private
Longhorn, OpenCost and Kiali DNS owners point to 10.42.0.247, which does not
answer HTTP from SinLessDesktop. Verify a dedicated LAN ingress address,
working TLS/renewal and source restrictions before replacing those records
or adding new ones. Longhorn is the first ready backend for that pilot.
Publish each private card only after a LAN test and off-LAN denial check.

### Grafana deployed

- `Kubernetes/bootstrap/rke2-prod/grafana-public.yaml` records the active
  HelmRelease, dedicated 1 GiB retained Longhorn block claim class, and
  narrowly scoped policies. Bootstrap requires the `monitoring` namespace.
- The initial login is `admin`. Retrieve the password locally from the
  SOPS-encrypted `grafana-rke2-admin.sops.yaml` in the Grafana secrets
  directory. Never copy a plaintext secret into Git. Flux decryption is
  not configured; replay through SOPS directly into kubectl.
- The public tunnel contains one observability hostname, Grafana. The
  Cloudflare DNS record is proxied. Public login returns HTTP 200 with
  valid TLS; an anonymous request to the protected user API returns 401.
  The authenticated internal API returns 200.
- This initial rollout is single-replica on wk-01. High availability,
  recurring Grafana backups, datasources, and private browser routes are
  not configured. Roll back Internet exposure by removing the exact
  Grafana DNS record and that exact tunnel rule while retaining the
  Grafana volume and Homepage rule.

### Dedicated block storage and monitoring pilot

- Approved new disk only: PVE-04 VM 9111 `scsi1`, 64 GiB,
  `local-lvm:vm-9111-disk-1`, serial `obslh9111v1`. VM boot disk
  `scsi0` was unchanged. The new, signature-free disk was formatted ext4
  and mounted by filesystem UUID at `/var/lib/longhorn/observability`.
  No reboot was performed. The mount is reserved for Longhorn.
- Longhorn disk `observability` on wk-02 reserves 8 GiB; the dedicated
  `longhorn-observability` class selects only that tag, retains volumes,
  and uses one replica. Do not advertise this as HA. Do not detach it
  while any retained volumes use it.
- The pinned Prometheus/Alertmanager pilot requests 8 GiB and 1 GiB,
  respectively. Prometheus retention is at most three days or 6 GB.
  Default alert rules are not migrated and notifications have a local
  no-delivery receiver. No Cloudflare routes were added for these services.
- A private browser gateway with valid TLS is not present. Loki, Mimir,
  and Tempo still require an approved object store, service-specific
  credentials, and ingestion/query verification before any route is enabled.

- Prometheus and Alertmanager are now healthy on the new block disk.
  Prometheus returned 31 up targets during the smoke test. Standalone
  Alertmanager returned its version through the internal v2 API.
- Grafana reads both ClusterIP services. Its Prometheus health check passed,
  and the Grafana Alerting proxy returned Alertmanager status and alerts
  to an authenticated admin. The generic Alertmanager plugin health
  endpoint is not supported in this build and returns plugin unavailable.
- Homepage links use Grafana Explore and Alerting behind sign-in, not
  external DNS for Prometheus or Alertmanager.

### Existing S3 option

- Operator selected an existing S3 service instead of installing Garage.
- Cloudflare R2 is the only existing S3-compatible service verified on
  December 20. Its current buckets are unrelated workloads or backups;
  do not share their buckets or credentials with telemetry.
- If approved, use dedicated private Standard buckets and a separately
  bucket-scoped Object Read & Write key for Loki, Mimir, and Tempo. Confirm
  the Mimir chart's bucket separation for blocks, ruler, and Alertmanager
  before creating buckets. Store only SOPS-encrypted Kubernetes Secret
  manifests; validate upload, readback, and delete with disposable objects.
- Start with short retention and narrow ingestion; use application-managed
  compaction/retention rather than expiring active data indiscriminately.
  Check account usage before enabling ongoing ingestion; R2 storage and
  requests can incur overages. No R2 resources changed during discovery.

### R2-backed private telemetry pilot

- Cloudflare R2 Standard buckets: sinless-rke2-loki, sinless-rke2-tempo,
  and sinless-rke2-mimir-{blocks,ruler,alertmanager}. Managed development
  URLs and public custom domains are disabled. Dedicated account tokens
  allow object read/write only for each service's buckets; cross-service
  access rejection and object write/read/delete were checked.
- Secrets are SOPS-encrypted under each service's secrets directory.
  Apply the encrypted manifests by piping SOPS decryption into kubectl
  as described above; do not enable Flux with a shared decryption key.
- Bootstrap manifests loki-r2-private.yaml, mimir-r2-private.yaml, and
  tempo-r2-private.yaml run single replicas using the dedicated Longhorn
  class. All use short 72-hour retention. This is not HA.
- Each backend passed a synthetic ingestion/query test (logs, Prometheus
  remote write, or OTLP traces respectively); Grafana datasource health
  passed for all three. Tests do not establish a backup restore or
  long-term bucket retention. No live log shipping, trace exporters, or
  Prometheus remote write forwarding were enabled.
- Grafana is the only public monitoring hostname. The three new backends
  have ClusterIP services and Grafana-only ingress policies; Homepage links
  use signed-in Grafana Explore. Standalone LAN browser routes and card
  API widgets were not deployed.
