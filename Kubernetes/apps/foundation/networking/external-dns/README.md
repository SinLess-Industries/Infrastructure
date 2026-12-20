# ExternalDNS

The first configured zone is the SinLess Industries domain, taken from the SINLESS_INDUSTRIES_DOMAIN variable in the SOPS-encrypted cluster-secrets Secret. Existing explicit zones remain allowed. ExternalDNS manages only explicit DNSEndpoint resources. Upsert-only mode prevents this transition from deleting managed records.

Each record is one file, kept in the owning app's dns directory. The suspended external-dns-records Kustomization collects those directories after ExternalDNS is ready. Do not add the same records to other active Kustomizations. The pinned ExternalDNS Helm chart already ships the DNSEndpoint CRD.

The six configured aliases reuse previously declared tunnel targets and match current application routes. No retired service names or new admin hostnames are declared. The SinLess Industries apex already resolves and no Kubernetes apex origin was confirmed. Choosing it as a default zone does not change that existing record. Confirm Cloudflare token scope and live tunnel routing before enabling either suspended reconciliation.
