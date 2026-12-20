# Istio system

The three Helm configurations remain in `istio-base/`, `istiod/`, and `istio-ingress/`. The root manifest creates the Istio namespace and includes shared configuration and policies. Install Istio and Kyverno CRDs before reconciling the applicable custom resources; directory order alone does not establish that dependency. The Cloudflare origin compatibility Service retains its existing fixed ClusterIP.
