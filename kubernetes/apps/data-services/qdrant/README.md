# Qdrant private pilot

This is a new single-node test deployment in `data-services`, not a migration. It uses a two-replica Longhorn class for its 2 GiB data claim; that does not make the Qdrant process itself highly available. The image is pinned to the manifest digest from the [official Qdrant registry](https://github.com/qdrant/qdrant/pkgs/container/qdrant%2Fqdrant/versions). There is no Ingress, gateway, or public DNS. Only matching pods in the same namespace can reach the API through the network policy; namespace operators and Kubernetes port-forward permissions must also be trusted. Use synthetic data only during the pilot.

Before enabling reconciliation, separately provision an age/GPG SOPS-protected Secret named `qdrant-pilot-auth` in `data-services`, with key `api-key`. Keep any plaintext out of Git and do not put it in command-line arguments. The Pod fails closed without the Secret. For an authorized desktop smoke test, use `kubectl --context admin@k8s-prod -n data-services port-forward svc/qdrant 16333:6333` with the default loopback bind. Check that `/readyz` succeeds, `/collections` fails without a key, and an authenticated query returns a known synthetic point. Also verify the network policy from both an explicitly labeled client pod and an unlabeled pod.

Before a cutover, take a [Qdrant collection snapshot](https://qdrant.tech/documentation/snapshots/) (or a full snapshot for this single-node pilot) after inserting a known synthetic point. Snapshot files land under `/qdrant/storage/snapshots` on the Velero-backed claim; live collection files are in the sibling `data` directory. Confirm Velero's R2 backup completed with the pod volume, restore into a disposable namespace, and test recovery from the native snapshot and the known query before changing clients. Velero excludes Secrets, so recover the API key separately via SOPS. Remove test snapshots after verification and monitor free space before creating more snapshots on this small claim.

### Desktop dashboard

The Platform card in Homepage opens [Qdrant's dashboard](http://127.0.0.1:13006/dashboard/) on the desktop. The card is an annotation-only HTTPRoute, with no gateway or backend. On another authorized workstation, start the same loopback-only forward before opening the link:

```sh
kubectl --context admin@k8s-prod -n data-services port-forward --address 127.0.0.1 svc/qdrant 13006:6333
```

Use the existing pilot API key when the UI prompts for it. Never put the key in the URL or Homepage annotations.
