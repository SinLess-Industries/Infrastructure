# Existing editable DNS records. Keep resource labels stable when editing a record.
resource "cloudflare_dns_record" "cname__domainconnect_41598e1e" {
  zone_id = local.zone_id
  name    = "_domainconnect.endless-codex.com"
  type    = "CNAME"
  content = "_domainconnect.gd.domaincontrol.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "cname_rsend_1e6f0489" {
  zone_id = local.zone_id
  name    = "rsend.endless-codex.com"
  type    = "CNAME"
  content = "rsend.forge.rmta.net"
  ttl     = 3600
  proxied = false
}

resource "cloudflare_dns_record" "cname_send_22ba23f8" {
  zone_id = local.zone_id
  name    = "send.endless-codex.com"
  type    = "CNAME"
  content = "send.forge.rmta.net"
  ttl     = 3600
  proxied = false
}

resource "cloudflare_dns_record" "cname_tracking_dcd83210" {
  zone_id = local.zone_id
  name    = "tracking.endless-codex.com"
  type    = "CNAME"
  content = "links2.resend-dns.com"
  ttl     = 3600
  proxied = false
}

resource "cloudflare_dns_record" "mx_apex_7a44e33f" {
  zone_id  = local.zone_id
  name     = "endless-codex.com"
  type     = "MX"
  content  = "receive.forge.rmta.net"
  ttl      = 3600
  priority = 10
}

resource "cloudflare_dns_record" "txt__dmarc_2d24154c" {
  zone_id = local.zone_id
  name    = "_dmarc.endless-codex.com"
  type    = "TXT"
  content = "v=DMARC1; p=none; adkim=r; aspf=r; rua=mailto:ab58f2276d0a483ea9be256000127a1d@dmarc-reports.cloudflare.net;"
  ttl     = 1
}

resource "cloudflare_dns_record" "txt_resend__domainkey_859a1774" {
  zone_id = local.zone_id
  name    = "resend._domainkey.endless-codex.com"
  type    = "TXT"
  content = "\"p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC+LA69O006lcVBUsBXddZN2obBiJbsfMXtMVkFAm2C29a1tQUTvcjtTO6QGict+zy2FAOuuW+KZfk/bnbvR6yPIekoZB3s82fGokkNJGLjy4xhdO5ww+Ry84g7eYcUG/PKLNKBxvL3PdL0BvJQC9zwC16Aqy49yPvyOPy8ACr6iwIDAQAB\""
  ttl     = 3600
}
