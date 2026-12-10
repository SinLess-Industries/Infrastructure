# First observability rollout

The production root enrolls the monitoring namespace and kube-state-metrics.
Alloy is enabled after its bootstrap Secret is installed. Metrics Server
remains suspended until its serving certificate gate is met. Verify the Flux OCI source, smoke test, and the cluster are Ready
before enabling each app.

1. **kube-state-metrics**: Enroll the `monitoring` namespace first. Alloy
   scrapes the internal Service. Confirm node readiness, pod restarts, and
   deployment replica counts in Grafana Cloud. Do not add a duplicate scraper
   or expose this Service to the LAN.
2. **Metrics Server** (`apps/kube-system/metrics-server`): The namespace
   already exists. Before enrollment, verify each kubelet serves a certificate
   trusted by the cluster CA with an InternalIP SAN. If Talos needs serving
   certificate bootstrap, configure it in Terraform and establish validated
   CSR approval and renewal first. Do not disable kubelet TLS verification.
   The chart separately supplies a certificate and trust bundle for the
   aggregated API. Verify the APIService is Available and
   `kubectl top nodes` and `kubectl top pods -A` return metrics.
3. **Alloy**: Create an expiring stack access policy token scoped only to
   `metrics:write` and `logs:write` for the SinLess Industries stack. Run
   `bash scripts/k8s-prod-alloy-auth.sh` on the admin desktop, entering the
   token at the hidden prompt. The installer stores the token in Kubernetes,
   never in Git. Resume Alloy through Git after the Secret is installed.
   Alloy sends kube-state-metrics, Kubernetes API metrics, CoreDNS and its own
   metrics to Grafana Cloud. It sends Warning events and logs from pod
   templates opted in with `observability.sinlessindustries.com/logs: "true"`
   to Loki. Both use `cluster=k8s-prod`. Do not blindly enable shipping for
   workloads that may log sensitive data. Kubelet/cAdvisor scraping waits for
   trusted serving certificates. Traces and profiles need instrumented apps;
   they are not required for the Kubernetes dashboard.

`task check:kubernetes` renders the standalone drafts without applying them.
