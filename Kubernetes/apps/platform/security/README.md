# Security

## Flux layout

The namespace root registers suspended, per-component Flux Kustomizations. Deployable manifests are under each release directory. DNS definitions stay app-owned and reconcile separately.

Kyverno policies reconcile after Kyverno. Velero backup creation remains disabled until R2 is configured. Verify security policy admission and monitoring CRDs before activation.
