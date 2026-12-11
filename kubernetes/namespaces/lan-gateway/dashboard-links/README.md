# Homepage dashboard discovery

Homepage watches HTTPRoute annotations. These metadata-only resources do not
attach to a Gateway, forward requests, or require DNS changes. They count as
HTTPRoute API objects, even though they do not serve traffic.

NetBox and Longhorn open through authenticated Kubernetes port forwards on the
desktop. Keep the listeners bound to 127.0.0.1, especially for Longhorn's admin UI.
The Grafana Cloud card links directly to the Kubernetes dashboard.

Desktop user services forward:
- NetBox: `kubectl --context admin@k8s-prod -n netbox port-forward --address 127.0.0.1 svc/netbox 13002:80`
- Longhorn: `kubectl --context admin@k8s-prod -n longhorn-system port-forward --address 127.0.0.1 svc/longhorn-frontend 13003:80`

After those apps exist, apply the metadata with
`kubectl --context admin@k8s-prod apply -k kubernetes/namespaces/lan-gateway/dashboard-links`.
Keep private URLs in annotations and never put credentials in annotations.
