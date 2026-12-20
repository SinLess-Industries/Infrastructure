# kube-system

The namespace root registers suspended Flux Kustomizations. Releases use inline values from the former values files; the shared config waits for Longhorn, the NVIDIA GPU Operator, and Istio base.

RKE2 currently configures its packaged Cilium CNI. Do not enable this separate Flux release while RKE2 manages Cilium, or before the cluster has working networking. Choose one owner and review kube-proxy settings before any migration. Confirm Prometheus Operator CRDs before enabling components that produce ServiceMonitors. Verify the target Kubernetes version against the pinned charts before unsuspending.
