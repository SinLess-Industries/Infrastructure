#!/bin/sh
set -eu
export LC_ALL=C
dpkg-query -W cloud-init qemu-guest-agent openssh-server
install -d -m 0755 /etc/cloud/cloud.cfg.d /etc/network/interfaces.d
printf '%s\n' 'datasource_list: [NoCloud, ConfigDrive]' > /etc/cloud/cloud.cfg.d/99-proxmox-datasource.cfg
rm -f /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
# Leave this session connected; the clone's first boot gets a fresh rendered network config.
printf '%s\n' 'source /etc/network/interfaces.d/*' 'auto lo' 'iface lo inet loopback' > /etc/network/interfaces
cloud-init clean --logs --seed --machine-id
rm -f /etc/ssh/ssh_host_* /home/packerbuild/.ssh/authorized_keys
rm -f /etc/sudoers.d/99-packer-bootstrap
passwd -l packerbuild >/dev/null
usermod -s /usr/sbin/nologin packerbuild
if [ "$#" -eq 1 ]; then case "$1" in /tmp/script_*.sh) rm -f "$1";; esac; fi
printf 'Template sealed: no build SSH key or build sudo access retained.\n'
