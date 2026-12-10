# First observability rollout

The production root enrolls the monitoring namespace and kube-state-metrics.
Metrics Server and Alloy are declared but suspended until the respective gates
below are met. Verify the Flux OCI source, smoke test, and the cluster are Ready
before enabling each app.

1. **kube-state-metrics**: Enroll the `monitoring` namespace first. Configure
   one Prometheus scrape job for `kube-state-metrics.monitoring.svc:8080`
   once Prometheus is in-cluster; use `cluster=k8s-prod` on ingested samples.
   Confirm node readiness, pod restarts, and deployment replica metrics.
   The service is internal and the chart has no Secret collector or RBAC
   access to Secrets. Don't add a second scraper or expose this Service to
   the LAN to reach it from the current Prometheus instance.
2. **Metrics Server** (`apps/kube-system/metrics-server`): The namespace
   already exists. Before enrollment, verify each kubelet serves a certificate
   trusted by the cluster CA with an InternalIP SAN. If Talos needs serving
   certificate bootstrap, configure it in Terraform and establish validated
   CSR approval and renewal first. Do not disable kubelet TLS verification.
   The chart separately supplies a certificate and trust bundle for the
   aggregated API. Verify the APIService is Available and
   `kubectl top nodes` and `kubectl top pods -A` return metrics.
3. **Alloy**: First provision Secret `alloy-loki` in `monitoring` with
   `url` (full HTTPS Loki push URL), `username` (Loki tenant ID), and
   `token` (scoped logs-write token). Deliver it from the private secrets
   workflow, not as a Secret manifest in the public artifact. The Deployment
   will not start without these keys. Only label pod templates that are
   approved to ship logs with `observability.sinlessindustries.com/logs: "true"`.
   Cluster-wide Warning events go to the same Loki destination with
   `cluster=k8s-prod`. Confirm an opted-in pod and a Warning event arrive,
   while Normal events and unlabeled pod logs do not. Metrics remain
   Prometheus-owned. The single Alloy replica avoids parallel collection; its
   transient positions can replay recent events after a restart, and a recreate
   rollout briefly stops collection.

`task check:kubernetes` renders the standalone drafts without applying them.
