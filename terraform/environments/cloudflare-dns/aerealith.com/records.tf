# Existing editable DNS records. Keep resource labels stable when editing a record.
resource "cloudflare_dns_record" "cname_mail_8557be02" {
  zone_id = local.zone_id
  name    = "mail.aerealith.com"
  type    = "CNAME"
  content = "send.forge.rmta.net"
  ttl     = 3600
  proxied = false
}

resource "cloudflare_dns_record" "cname_tracking_be86661f" {
  zone_id = local.zone_id
  name    = "tracking.aerealith.com"
  type    = "CNAME"
  content = "links1.resend-dns.com"
  ttl     = 3600
  proxied = false
}

resource "cloudflare_dns_record" "cname_www_f8af9414" {
  zone_id = local.zone_id
  name    = "www.aerealith.com"
  type    = "CNAME"
  content = "aerealith.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "mx_apex_5ee1c894" {
  zone_id  = local.zone_id
  name     = "aerealith.com"
  type     = "MX"
  content  = "receive.forge.rmta.net"
  ttl      = 3600
  priority = 4
}

resource "cloudflare_dns_record" "mx_send_24b585a1" {
  zone_id  = local.zone_id
  name     = "send.aerealith.com"
  type     = "MX"
  content  = "feedback-smtp.us-east-1.amazonses.com"
  ttl      = 3600
  priority = 10
}

resource "cloudflare_dns_record" "txt_apex_b1e2fddc" {
  zone_id = local.zone_id
  name    = "aerealith.com"
  type    = "TXT"
  content = "\"v=spf1 include:amazonses.com ~all\""
  ttl     = 1
}

resource "cloudflare_dns_record" "txt__dmarc_634e34f5" {
  zone_id = local.zone_id
  name    = "_dmarc.aerealith.com"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s; rua=mailto:759de2632ab34fe38da1b066c8714589@dmarc-reports.cloudflare.net,mailto:timothy.pierce444@gmail.com; pct=100\""
  ttl     = 1
}

resource "cloudflare_dns_record" "txt_resend__domainkey_91c62abb" {
  zone_id = local.zone_id
  name    = "resend._domainkey.aerealith.com"
  type    = "TXT"
  content = "\"p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC11Ix0DQ6/4/zrq3mRbfpL1sWmvXD0lS8kQ+JA7IgnAlSF7NJCg92LTJSqEArlG13lJtCo26nHGpDzybyHDkxxqHAclZuKIL5JAeCfAsdsXkm2+lxl1SHrIFrv+GNLr23ECf6aqb/EJWHfCXz9Yc60SGuuLULtZ/aDDYIAw/4eawIDAQAB\""
  ttl     = 3600
}

resource "cloudflare_dns_record" "txt_send_9280bc1b" {
  zone_id = local.zone_id
  name    = "send.aerealith.com"
  type    = "TXT"
  content = "\"v=spf1 include:amazonses.com ~all\""
  ttl     = 3600
}
