# Existing editable DNS records. Keep resource labels stable when editing a record.
resource "cloudflare_dns_record" "cname__526f9c77177882842071e91cb8a8621c_www_af9809fd" {
  zone_id = local.zone_id
  name    = "_526f9c77177882842071e91cb8a8621c.www.sinlessindustries.com"
  type    = "CNAME"
  content = "_563fde1dce85b97d7620e6cbe388474b.jkddzztszm.acm-validations.aws"
  ttl     = 1
}

resource "cloudflare_dns_record" "cname__874872b852a1d54de9c8c44768aa5713_pactsieve_c97ea84b" {
  zone_id = local.zone_id
  name    = "_874872b852a1d54de9c8c44768aa5713.pactsieve.sinlessindustries.com"
  type    = "CNAME"
  content = "_e6593b710b3e78a063837e99e020d2c8.wzccmgtwzk.acm-validations.aws"
  ttl     = 1
}

resource "cloudflare_dns_record" "cname__b3c61218c2e98b9f66d8c69139b5ef8a_b5937b33" {
  zone_id = local.zone_id
  name    = "_b3c61218c2e98b9f66d8c69139b5ef8a.sinlessindustries.com"
  type    = "CNAME"
  content = "_8cb916ea43a051652f6f9ff01ff406c1.jkddzztszm.acm-validations.aws"
  ttl     = 1
}

resource "cloudflare_dns_record" "cname_docs_c339581d" {
  zone_id = local.zone_id
  name    = "docs.sinlessindustries.com"
  type    = "CNAME"
  content = "efd1d4fa-03f0-4b91-af15-ab27266507aa.cfargotunnel.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "cname__fcd621d6bdb73388045f90290c01e173_forgekit_9735c700" {
  zone_id = local.zone_id
  name    = "_fcd621d6bdb73388045f90290c01e173.forgekit.sinlessindustries.com"
  type    = "CNAME"
  content = "_ac7becaaa8a1067e4e4abd428b79ed72.wzccmgtwzk.acm-validations.aws"
  ttl     = 1
}

resource "cloudflare_dns_record" "cname_forgekit_f453affc" {
  zone_id = local.zone_id
  name    = "forgekit.sinlessindustries.com"
  type    = "CNAME"
  content = "web.polsia.app"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "cname_homepage_01c31556" {
  zone_id = local.zone_id
  name    = "homepage.sinlessindustries.com"
  type    = "CNAME"
  content = "c61d09d6-f621-45f9-8f8a-59840cc4501e.cfargotunnel.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "cname_pactsieve_d0c08521" {
  zone_id = local.zone_id
  name    = "pactsieve.sinlessindustries.com"
  type    = "CNAME"
  content = "web.polsia.app"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "cname_rsend_e0182784" {
  zone_id = local.zone_id
  name    = "rsend.sinlessindustries.com"
  type    = "CNAME"
  content = "send.forge.rmta.net"
  ttl     = 1
  proxied = false
  comment = "Resend"
}

resource "cloudflare_dns_record" "cname_apex_7a65b5ed" {
  zone_id = local.zone_id
  name    = "sinlessindustries.com"
  type    = "CNAME"
  content = "www.sinlessindustries.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "cname_www_c91e8b62" {
  zone_id = local.zone_id
  name    = "www.sinlessindustries.com"
  type    = "CNAME"
  content = "web.polsia.app"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "mx_send_55e0247e" {
  zone_id  = local.zone_id
  name     = "send.sinlessindustries.com"
  type     = "MX"
  content  = "feedback-smtp.us-east-1.amazonses.com"
  ttl      = 1
  priority = 10
  comment  = "Resend return-path"
}

resource "cloudflare_dns_record" "txt__dmarc_daab6e0f" {
  zone_id = local.zone_id
  name    = "_dmarc.sinlessindustries.com"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; adkim=s; aspf=r;\""
  ttl     = 1
  comment = "No mail sent from this domain"
}

resource "cloudflare_dns_record" "txt_resend__domainkey_5c92e63d" {
  zone_id = local.zone_id
  name    = "resend._domainkey.sinlessindustries.com"
  type    = "TXT"
  content = "\"p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDHwUvZJ3CMeGa+fEUkJgvo068tvwxhm1Sw9NYVNV2QxxBndf82WA6zF+4nvGvh8GEk+YnTeCQ+rphDiKhy4kpo/9s8EVjw9GAuSocVUPp0tBf/9fFbUXckHkaMYYAKeDMnCKzgwKCDVFN59R7pMQE3eP77ugv2qlJnxH1sTNrbxwIDAQAB\""
  ttl     = 1
  comment = "Resend DKIM"
}

resource "cloudflare_dns_record" "txt_send_091bbb30" {
  zone_id = local.zone_id
  name    = "send.sinlessindustries.com"
  type    = "TXT"
  content = "\"v=spf1 include:amazonses.com ~all\""
  ttl     = 1
  comment = "Resend return-path SPF"
}

resource "cloudflare_dns_record" "txt_apex_a5b9cbed" {
  zone_id = local.zone_id
  name    = "sinlessindustries.com"
  type    = "TXT"
  content = "\"v=spf1 include:_spf.mx.cloudflare.net include:amazonses.com ~all\""
  ttl     = 1
}

resource "cloudflare_dns_record" "unifi_public" {
  zone_id = local.zone_id
  name    = "unifi.sinlessindustries.com"
  type    = "CNAME"
  content = "efd1d4fa-03f0-4b91-af15-ab27266507aa.cfargotunnel.com"
  ttl     = 1
  proxied = true
  comment = "Public UniFi sign-in over authenticated Cloudflare Tunnel origin"
}
