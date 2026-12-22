# Production worker expansion

The new Debian 13 VMs are staged from the host-local templates. Keep them off until the DHCP exclusion is verified.

| Node | VM | Proxmox host | Target static IP | vCPU / RAM / boot disk |
| --- | ---: | --- | --- | --- |
| rke2-prod-wk-03 | 9112 | pve-01 | 10.42.0.230 | 2 / 4 GiB / 48 GiB |
| rke2-prod-wk-04 | 9113 | pve-03 | 10.42.0.231 | 3 / 6 GiB / 64 GiB |
| rke2-prod-wk-05 | 9114 | pve-04 | 10.42.0.232 | 4 / 8 GiB / 64 GiB |

UniFi's Default network is 10.42.0.1/24. Its DHCP pool was verified as 10.42.0.6–10.42.0.239. Set its upper end to 10.42.0.229, preserving the existing DHCP options and subnet. Addresses .230–.234 showed no known DHCP assignments or current ARP replies; recheck immediately before booting. Preserve and document existing cluster IPs .235–.239.

| Node | IP | NIC MAC |
| --- | --- | --- |
| rke2-prod-cp-01 | 10.42.0.235 | BC:24:11:52:80:C6 |
| rke2-prod-cp-02 | 10.42.0.236 | BC:24:11:9F:D0:A0 |
| rke2-prod-cp-03 | 10.42.0.237 | BC:24:11:D7:BF:55 |
| rke2-prod-wk-01 | 10.42.0.238 | BC:24:11:58:58:2A |
| rke2-prod-wk-02 | 10.42.0.239 | BC:24:11:A8:50:82 |
| rke2-prod-wk-03 | 10.42.0.230 | BC:24:11:72:D5:36 |
| rke2-prod-wk-04 | 10.42.0.231 | BC:24:11:49:28:00 |
| rke2-prod-wk-05 | 10.42.0.232 | BC:24:11:47:8D:34 |

Use supported UniFi settings/API for the pool and fixed assignments. Do not edit UniFi's database. On the new VMs set /24, gateway 10.42.0.1 and private DNS 10.42.0.253 / .254. Verify their SSH host keys from the Proxmox guest agent. Join with the existing RKE2 version and agent-only token, without changing the control plane. Validate Cilium, Istio CNI, readiness and representative workloads before declaring success. Reconcile VM state in Terraform without replacing existing machines.
