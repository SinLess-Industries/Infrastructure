# Private DNS example (not deployed)

The example release is suspended and not reconciled by any kustomization. First verify the cluster can reach the BIND primary and both LAN resolvers agree. Populate an encrypted Kubernetes Secret with the app-update credential, not the transfer credential. Use only explicit DNSEndpoint resources labeled dns.sinlessindustries.com/scope=private.

Before enabling any private DNSEndpoint, configure the separate Cloudflare ExternalDNS controller to exclude local.sinlessindustries.com and its descendants. Confirm its dry run ignores private test names. Otherwise both controllers can watch the same source. Do not activate the example before the production cluster is initialized.
