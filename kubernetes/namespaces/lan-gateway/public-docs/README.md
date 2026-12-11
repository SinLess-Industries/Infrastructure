# Public docs preview

Built from public [Sinless777/Docs](https://github.com/Sinless777/Docs)
commit `ca7813b77073c1e5ebf8ee13e1d11b61ea085f6e` with Node 24,
`npm ci --ignore-scripts` and `npm run build`. This deployment contains
only Astro's generated static output. Assets are split across ConfigMaps
below Kubernetes' per-object limit and projected read-only.

Preview with `kubectl --context admin@k8s-prod -n lan-gateway port-forward
svc/public-docs 13008:8080`, then visit `http://127.0.0.1:13008/`.
There is no Gateway binding, public DNS change, or Cloudflare Tunnel
cutover. The current public origin remains live. For the public cutover,
test a distinct preview hostname and confirm the rollback origin first.
