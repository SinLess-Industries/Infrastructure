#!/usr/bin/env python3
"""Validate Ansible-owned network inputs and emit only non-secret Terraform values."""
import ipaddress as ip
import json
import sys


def compile_inputs(payload):
    cfg, network, phase = (payload[k] for k in ("cluster", "network", "phase"))
    pod, service = (ip.IPv4Network(network[k]) for k in ("cluster_cidr", "service_cidr"))
    dns = ip.IPv4Address(network["cluster_dns"])
    if pod.overlaps(service) or dns not in service or dns in (service.network_address, service.broadcast_address):
        raise ValueError("pod/service CIDRs overlap or cluster DNS is outside the usable service range")
    routed = [ip.IPv4Network(c) for c in cfg["routed_networks"]]
    source = cfg["nodes"]
    fields = {"vm_id", "target_node", "role", "cores", "memory_mib", "disk_gib", "bridge", "vlan_id", "ipv4_cidr", "gateway"}
    if source and (not cfg["dns_servers"] or not cfg["ssh_public_keys"]):
        raise ValueError("new guests require explicit DNS servers and public SSH keys")
    if phase == "plan" and not source:
        raise ValueError("live planning requires an explicitly chosen VM layout")
    for resolver in cfg["dns_servers"]:
        address = ip.ip_address(resolver)
        if address.is_loopback or address.is_link_local or address.is_unspecified:
            raise ValueError("guests need reachable DNS resolvers, not host-local addresses")
    nodes, ips, vmids, control_hosts = {}, set(), set(), []
    for name, item in source.items():
        if not isinstance(item, dict) or fields - {"vlan_id"} - item.keys() or item.keys() - fields:
            raise ValueError("invalid node fields for " + name)
        template = cfg["templates"][item["target_node"]]
        addr, gateway = ip.IPv4Interface(item["ipv4_cidr"]), ip.IPv4Address(item["gateway"])
        if gateway not in addr.network or addr.ip == gateway or addr.ip in (addr.network.network_address, addr.network.broadcast_address):
            raise ValueError("invalid static guest address or gateway for " + name)
        if phase == "plan" and any(addr.ip in ip.IPv4Network(cidr) for cidr in ("192.0.2.0/24", "198.51.100.0/24", "203.0.113.0/24")):
            raise ValueError("example addresses cannot be used in a live plan")
        if addr.ip in ips or item["vm_id"] in vmids:
            raise ValueError("duplicate guest IP or VM ID")
        if not isinstance(item["vm_id"], int) or not 9100 <= item["vm_id"] <= 9999:
            raise ValueError("only the new-cluster VM ID range 9100–9999 is allowed")
        if item["role"] not in ("control_plane", "worker"):
            raise ValueError("unknown Kubernetes node role")
        if item["role"] == "control_plane":
            control_hosts.append(item["target_node"])
        ips.add(addr.ip)
        vmids.add(item["vm_id"])
        routed.append(addr.network)
        nodes[name] = dict(item, template_id=template["id"], storage=template["storage"])
    if nodes and (len(control_hosts) not in (1, 3) or len(control_hosts) != len(set(control_hosts))):
        raise ValueError("choose one control-plane node or spread three across separate hypervisors")
    if any(pod.overlaps(lan) or service.overlaps(lan) for lan in routed):
        raise ValueError("pod or service network overlaps a LAN, VPN, or node subnet")
    tf = {k: cfg[k] for k in ("cluster_name", "proxmox_api_url", "bootstrap_user", "ssh_public_keys", "dns_servers")}
    tf["nodes"] = nodes
    start_requested = cfg.get("start_requested", False)
    addresses_reserved = cfg.get("addresses_reserved", False)
    if not isinstance(start_requested, bool) or not isinstance(addresses_reserved, bool):
        raise ValueError("start_requested and addresses_reserved must be booleans")
    override_addresses = cfg.get("start_on_unreserved_verified_addresses", [])
    if not isinstance(override_addresses, list) or any(not isinstance(x, str) for x in override_addresses):
        raise ValueError("the approved address override must be a list of explicit addresses")
    if override_addresses:
        checked = [ip.IPv4Address(x) for x in override_addresses]
        if len(checked) != len(set(checked)) or set(checked) != ips:
            raise ValueError("the approved in-pool exception must exactly match the chosen node addresses")
    tf["start_nodes"] = start_requested and (addresses_reserved or bool(override_addresses))
    return {"terraform": tf, "pod_cidr": str(pod), "service_cidr": str(service), "cluster_dns": str(dns)}


if __name__ == "__main__":
    try:
        print(json.dumps(compile_inputs(json.load(sys.stdin)), sort_keys=True))
    except (TypeError, ValueError, KeyError) as exc:
        sys.exit("Kubernetes input validation failed: " + str(exc))
