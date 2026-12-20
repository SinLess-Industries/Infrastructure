# Platform data services

This group declares the data-services namespace. Garage, NATS, and KubeBlocks have separate, suspended Flux Kustomizations and release directories. Garage public DNS names stay the same.

Garage needs its SOPS-managed credentials in data-services before reconciliation. The KubeBlocks chart is staged for the operator only; it needs its matching upstream CRDs before activation. No Redis deployment or other add-on is introduced here. Moving namespace metadata does not migrate persistent data.
