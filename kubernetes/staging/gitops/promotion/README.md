The old production publisher stays disabled. The desktop gate checks the
staging OCI source, observed Flux revision, deployment and HTTP responses.
On success it signs the source commit. The hosted workflow verifies the
signature and only replaces the Private Docs workload in the known production
baseline. This covers the Git-managed workload, not out-of-band site content or
networking. The staging copy of the private content is not part of the bundle.
The staging failure path emits a Grafana signal for Discord Homelab.

Install the timer as the desktop user with access to the staging kubeconfig
and the GitHub Actions workflow. The worktree and private signing key must
stay available on the desktop; no promotion happens while it is offline.
Keep the signing key out of Git. Disable the timer to pause promotion.

The current signed scope (docs-scope/v2) contains the Private Docs workload
and Public Docs workload, service and assets. Both must be Ready on the exact
same staging artifact and pass content checks before signing. The production
bundle is reconstructed from the frozen known-good baseline plus those four
allowlisted files. The legacy publisher must remain disabled.

## Next application groups

- Homepage: synthetic widget credentials, isolated service discovery and
  read-only RBAC; verify cards, page rendering and widgets without contacting
  the production Proxmox API.
- OpenCost and observability: staging-only metric source; verify collection,
  queries and UI without writing production telemetry.
- NetBox, Semaphore, PostgreSQL, NATS and Qdrant: disposable seeded data,
  persistence and protocol checks; rehearse backup/restore and migrations.
- Storage, DNS, gateway, Flux, issuers and secret controllers: separate
  infrastructure suites and disposable dependencies; never use the live
  cluster as a test fixture. Paused pilots remain paused.

Do not include another app in the scoped production publisher until its
matching staging tests and immutable inputs have been verified.

## OpenCost
The signed v6 scope adds the OpenCost release to the two docs sites, Homepage
and Qdrant. OpenCost must return a nonzero staging namespace allocation both
directly and through its dashboard. Only the non-root configuration and
digest-pinned image overrides can differ from the frozen production release.
The staging Prometheus configuration and kubelet CA never enter production.

## NATS

Scope v7 requires an authenticated, three-replica staging JetStream stream.
The gate removes its leader, reads the synthetic message through a survivor,
then verifies all replicas recover on their original staging volumes. A
single staging node cannot validate host or Longhorn failure. The production
publisher permits only digest-pinned server image changes, not chart,
clustering, storage, authentication or networking changes. Allow 480 seconds
for the desktop gate service to run the full suite.

## NetBox

Scope v8 requires exact-revision staging apply, healthy NetBox dependencies,
and a staging-only login, synthetic device insert and persistence check
after web pod replacement. Automatic promotion allows only a digest-pinned
NetBox 4.7 patch image in the HelmRelease. No storage, chart, database,
cache, route or credentials changes are included.

## Semaphore

Scope v9 requires staged authentication, a localhost Ansible job, and
matching persisted job output after replacement on the same volume. Only
digest-pinned Semaphore 2.20 patch images are eligible. The test never uses
production hosts, inventories, data, credentials, or network routes.
