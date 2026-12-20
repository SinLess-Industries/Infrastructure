# Production applications

The folder layers are an organization and Flux planning aid, not a cluster entry point. The production bootstrap and app reconciliation still need to be configured explicitly.

| Layer | Namespace groups | Purpose |
| --- | --- | --- |
| [foundation](foundation/) | kube-system, istio-system, networking | Cilium, storage and GPU support, Istio, certificates, DNS, and ingress |
| [platform](platform/) | gitops, monitoring, security, data-services, operations, automation | CI runners, observability, security, Velero, [shared data services](platform/data-services/), and [operator tools](platform/operations/), and [automation](platform/automation/) |
| [workloads](workloads/) | aerealith-ai, sinless-games, sinless-industries, endless-codex | Application services and their namespace-specific policies |

Keep namespace setup, chart values, and app configuration together within their namespace groups. Some shared components span layers, so Flux dependencies must be defined per component rather than inferred from directory names. Do not store plaintext credentials in this tree.
