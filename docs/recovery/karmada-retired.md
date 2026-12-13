# Production Karmada recovery
The old etcd contents were restored into `automation/etcd-data-etcd-0`. Keep
this claim and the original Retain volume. The production Kustomization stays
suspended. Chart v1.19.0 renders into `automation` with these values, but its
default pods and Helm hooks do not satisfy that namespace's restricted Pod
Security policy. Do not weaken the policy for the whole namespace or create
the old namespace again. Validate a workload-specific solution in staging
and check member registration and control-plane credentials before starting
the restored etcd. This is separate from the working staging Karmada pilot.
