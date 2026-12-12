# Import existing IDs instead of attempting to recreate these records.
import {
  to = cloudflare_dns_record.cname_mail_8557be02
  id = "${local.zone_id}/8557be024074bc5b433cb808a2fdf85c"
}

import {
  to = cloudflare_dns_record.cname_tracking_be86661f
  id = "${local.zone_id}/be86661f3aafe409557e4ccbb19ffebe"
}

import {
  to = cloudflare_dns_record.cname_www_f8af9414
  id = "${local.zone_id}/f8af9414aef029d21296b5f23fc1ce89"
}

import {
  to = cloudflare_dns_record.mx_apex_5ee1c894
  id = "${local.zone_id}/5ee1c894b74a8760015f5635d040af42"
}

import {
  to = cloudflare_dns_record.mx_send_24b585a1
  id = "${local.zone_id}/24b585a1981d97c1521873a73bd41559"
}

import {
  to = cloudflare_dns_record.txt_apex_b1e2fddc
  id = "${local.zone_id}/b1e2fddc678da19988cfb6fbdcb9bc62"
}

import {
  to = cloudflare_dns_record.txt__dmarc_634e34f5
  id = "${local.zone_id}/634e34f5d9c95af753f16df1b07472db"
}

import {
  to = cloudflare_dns_record.txt_resend__domainkey_91c62abb
  id = "${local.zone_id}/91c62abb00c715787be0e9f3fd677075"
}

import {
  to = cloudflare_dns_record.txt_send_9280bc1b
  id = "${local.zone_id}/9280bc1bd1e43578ecb8145861cd66fe"
}
