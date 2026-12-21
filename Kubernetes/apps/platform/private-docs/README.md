# Private infrastructure documentation

The source for this Astro site is the private `SinLess-Industries/private-docs`
repository. This directory manages only its Kubernetes runtime. It is grouped
under the platform layer, not inside the shared `operations` namespace.

## Closed by default

The namespace, restricted pod policy, service account, internal service, and
default-deny network policy are declared here. There is no Ingress, Gateway route,
NodePort, or public LoadBalancer. The Deployment has zero replicas and an
intentionally unresolvable image. A cluster/network plugin that enforces
Kubernetes NetworkPolicy is required.

## Enable with authenticated access

1. Check how the Astro source is built and publish an image to a **private** OCI
   repository. Pin the verified digest in the Deployment. The image must listen
   on HTTP 8080, have a numeric non-root user and a read-only root filesystem, and
   return success at `/`. A static export can use a small unprivileged web server.
   If this is an SSR build, verify its egress and writable-path needs separately;
   default deny assumes no outbound traffic.
2. If the registry is private, provision a read-only image pull secret inside
   `private-docs` through the existing encrypted secret process and reference it
   on the ServiceAccount. Do not commit plaintext credentials.
3. Configure an identity-gated route (for example, Cloudflare Access in front of a
   dedicated Tunnel connector). Create the access policy before publishing the
   tunnel hostname. Use the internal origin
   `http://private-docs.private-docs.svc.cluster.local:8080`. Give the connector an
   exact, dedicated pod label and only then adapt the NetworkPolicy example.
   Never allow the entire networking namespace or reuse an unrestricted origin.
4. Enable replicas in a reviewed change. Verify an authenticated request succeeds,
   an anonymous external request is denied, and ordinary cluster pods cannot reach
   the origin. No private site content or registry credentials belong in this repo.
