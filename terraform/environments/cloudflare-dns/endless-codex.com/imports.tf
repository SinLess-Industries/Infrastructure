# Import existing IDs instead of attempting to recreate these records.
import {
  to = cloudflare_dns_record.cname__domainconnect_41598e1e
  id = "${local.zone_id}/41598e1e838896bebebefcef2b6d14d6"
}

import {
  to = cloudflare_dns_record.cname_rsend_1e6f0489
  id = "${local.zone_id}/1e6f04899c2119a4d439dbb8c590e25b"
}

import {
  to = cloudflare_dns_record.cname_send_22ba23f8
  id = "${local.zone_id}/22ba23f8a8cdc43ba08b7b9e9b525ee9"
}

import {
  to = cloudflare_dns_record.cname_tracking_dcd83210
  id = "${local.zone_id}/dcd8321023a4a9b48837745cc7dd22f1"
}

import {
  to = cloudflare_dns_record.mx_apex_7a44e33f
  id = "${local.zone_id}/7a44e33fb4dd02af7aabdfe212ba5ebd"
}

import {
  to = cloudflare_dns_record.txt__dmarc_2d24154c
  id = "${local.zone_id}/2d24154c978cdf854ca58972ba98cdd9"
}

import {
  to = cloudflare_dns_record.txt_resend__domainkey_859a1774
  id = "${local.zone_id}/859a1774807433939507b0c2d7a2ac13"
}
