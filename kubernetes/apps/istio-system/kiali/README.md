# Kiali private pilot

Kiali server chart 2.34.1 is pinned for Istio 1.32.x; see the [upstream
compatibility table](https://kiali.io/docs/installation/installation-guide/prerequisites/#version-compatibility).
This starts as UI and discovery only. It does not install Istio Ambient or
enroll any workloads. The empty `mesh-echo` namespace is reserved for a future
test workload and does not change how Istio handles other namespaces.

The UI is ClusterIP only. An annotated HTTPRoute supplies a Homepage card
without a Gateway parent, backend, DNS change, or network exposure. The card
opens the localhost URL below and requires the desktop port-forward.
Authentication uses a short-lived Kubernetes token. The chart runs in
view-only mode and discovers only `istio-system` and `mesh-echo`. The
separate human-login service account has read access to workload and mesh
resources in `mesh-echo` only, with no Secrets, pod logs, port forwarding or
workload writes. Kiali's own service account uses the chart's viewer roles
(including Istio debug port forwarding) in its discovery namespaces, plus
permission to get only the two selected Namespace names.

Once Flux reconciles this pilot, on the desktop:

```bash
kubectl --context admin@k8s-prod -n istio-system port-forward --address 127.0.0.1 svc/kiali 13004:20001
```

Open <http://127.0.0.1:13004/kiali/>. In a separate local terminal request a
short-lived token and copy it directly to the Wayland clipboard:

```bash
kubectl --context admin@k8s-prod -n mesh-echo create token kiali-pilot-viewer --duration=15m | wl-copy
# After signing in:
wl-copy --clear
```

Use that token, not an admin or Kiali-server token. Verify login is required,
`mesh-echo` is the only namespace visible to that login, and mutating actions
are unavailable. Do not commit or paste any token in chat.

## Enable traffic and metrics later

There is no verified Prometheus query backend for mesh telemetry yet. Alloy
is the collector, not Kiali's Prometheus query endpoint; its Grafana Cloud
remote-write URL and write token cannot be reused for queries. Prometheus,
Grafana, custom dashboards and tracing integrations are disabled here.
Expect no traffic graph or latencies until all of these are verified:

1. Confirm Ambient components are ready, then enroll only `mesh-echo` and
   add disposable workloads. Add a waypoint for HTTP-level telemetry.
2. Send sample traffic and verify Istio request metrics (for example
   `istio_requests_total`) with the correct source/destination namespaces
   in a private Prometheus-compatible query backend. Repeat with a failed
   request.
3. Set `external_services.prometheus.enabled: true` and
   `external_services.prometheus.url` to that verified query base URL.
   For an authenticated backend, use separate read-only credentials from
   a SOPS-protected Secret, not literal Helm values. Verify the graph and
   namespace boundaries again before opening any LAN route.

Before removing this pilot, check whether anything now depends on the
`mesh-echo` namespace; Flux pruning can remove that namespace and its contents.
