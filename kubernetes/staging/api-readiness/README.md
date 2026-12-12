# Kubernetes API readiness failover drill

Run from the NixOS desktop with Docker, kubectl, Python 3 and OpenSSL:

    bash kubernetes/staging/api-readiness/test.sh

Requires the existing staging kubeconfig. The script verifies staging's
API address and sole node before making changes. It creates one temporary
service account with permission to GET /readyz and uses a short-lived token.
Filesystem and container listeners are local; no listener is published to
the LAN. The script removes its container, fixture, role and identity on exit.

HAProxy uses authenticated HTTPS checks with CA and hostname validation.
Client TLS passes through unchanged. A local fixture relays real requests
to Talos staging, but can return 503 or stall on the health check without
closing its data port. The backup backend is the real staging API. The
probe verifies the HAProxy backend counters and makes authenticated
Kubernetes API calls before failure, after failover and after recovery.

This validates backend selection with new connections, not control-plane
HA: staging has one real API server. It does not test a hard power loss,
clients with long-lived watches, the availability of the load balancer
itself, or a production endpoint migration. Production needs at least two
independent load balancers, real control-plane backends, scoped expiring
probe authentication and a rollback path. The short test-only TCP timeouts
are not production settings.

Observed on 2026-12-12: 503 removal in 0.91 s, restoration in 0.81 s,
and timeout removal in 4.64 s. All 36 authenticated Kubernetes requests
passed, including 24 routed to the backup after detection.
