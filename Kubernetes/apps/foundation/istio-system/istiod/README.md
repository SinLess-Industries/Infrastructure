# istiod

The Istio system parent applies this suspended Flux Kustomization. It depends on istio-base and reconciles the release subdirectory, which contains the HelmRelease with its original values inlined. Confirm the selected chart and control-plane revision against the target Kubernetes version before enabling it.
