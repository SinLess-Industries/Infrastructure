# Monitoring

## Flux layout

The namespace root registers suspended, per-component Flux Kustomizations. Deployable manifests are under each release directory. DNS definitions stay app-owned and reconcile separately.

Prometheus rules wait for the operator CRDs. Shared monitoring configuration waits for Prometheus, Grafana, and Istio base. Keep existing Garage credentials and verify bucket setup before enabling storage-backed services.
