# Gitops

## Flux layout

The namespace root registers suspended, per-component Flux Kustomizations. Deployable manifests are under each release directory. DNS definitions stay app-owned and reconcile separately.

The current GitHub ARC OCI charts replace the legacy chart. Only controller resource and replica settings were carried into the new chart; the original values are archived and are not rendered. The suspended org runner set uses the existing controller-manager GitHub App Secret name, scales from zero to two initially, and waits for its controller. Confirm credential scope and runner sizing before enabling.
