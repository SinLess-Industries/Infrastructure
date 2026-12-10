# Kiali private pilot

Kiali server chart 2.34.1 is pinned for Istio 1.32.x; see the [upstream
compatibility table](https://kiali.io/docs/installation/installation-guide/prerequisites/#version-compatibility).
The only enrolled workloads are a disposable HTTP client and server in
`mesh-echo`. This pilot uses Istio sidecars, not Ambient, and does not
change mesh enrollment elsewhere.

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

## View pilot traffic

In Kiali, open **Traffic Graph** and select `mesh-echo` and **Last 5 minutes**.
The private Prometheus instance scrapes the two sidecars on port 15090. It
keeps up to 24 hours of ephemeral data, and its query port is limited to Kiali
by NetworkPolicy. The client continuously sends one successful and one
deliberately missing request, so the graph shows both HTTP 200 and 404.
The 404s are expected test traffic, not production errors.

Only this disposable namespace allows the capabilities Istio's init container
needs to configure pod networking. Its viewer remains read-only. The pilot is
pinned to worker-02 to avoid intermittent registry DNS on other workers.
Prometheus here is not the cluster monitoring backend and does not change Alloy
or Grafana Cloud. Keep this pilot separate when introducing Ambient.
