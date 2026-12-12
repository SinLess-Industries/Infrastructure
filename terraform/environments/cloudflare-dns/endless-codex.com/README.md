# endless-codex.com

7 editable records in Terraform; 1 Cloudflare-owned records below. State is isolated for this domain.

| Type | Name | Target | Owner |
| --- | --- | --- | --- |
| AAAA | `dev.endless-codex.com` | `100::` | Cloudflare Workers custom domain |

The Endless Codex production Terraform state was checked and has no DNS records. Keep `phase4.dns` empty in the application repository to avoid dual ownership.
