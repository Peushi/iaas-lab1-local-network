#!/usr/bin/env bash
# install_netplan.sh — Lab 1: install the netplan file of a role and make the clone unique.
#
# Usage (inside the VM, from the VM CONSOLE, not from an SSH session):
#   sudo bash install_netplan.sh <gw|web|db>
#
# What it does (once per clone):
#   - sets the hostname
#   - regenerates the machine-id and the SSH host keys (clones start identical)
#   - disables the installer network config (cloud-init) to avoid two conflicting files
#   - installs <role>.yaml as /etc/netplan/50-lab.yaml (chmod 600) and runs 'netplan try'
set -euo pipefail

ROLE="${1:-}"
case "$ROLE" in gw|web|db) ;; *) echo "Usage: sudo bash $0 <gw|web|db>" >&2; exit 1;; esac
[ "$(id -u)" -eq 0 ] || { echo "ERROR: run with sudo." >&2; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/$ROLE.yaml"
[ -f "$SRC" ] || { echo "ERROR: $SRC not found." >&2; exit 1; }
say() { printf '\n==> %s\n' "$*"; }

say "Interfaces of this VM (check that the names match $ROLE.yaml)"
ip -br link
for nic in $(grep -oE 'enp0s[0-9]+' "$SRC" | sort -u); do
  ip link show "$nic" >/dev/null 2>&1 || { echo "ERROR: interface $nic does not exist here. Edit $SRC with the real names." >&2; exit 1; }
done

say "Hostname -> $ROLE"
hostnamectl set-hostname "$ROLE"
if grep -q '^127\.0\.1\.1' /etc/hosts; then sed -i "s/^127\.0\.1\.1.*/127.0.1.1 $ROLE/" /etc/hosts; else echo "127.0.1.1 $ROLE" >> /etc/hosts; fi

MARK=/var/lib/lab1-identity-reset
if [ ! -f "$MARK" ]; then
  say "Clone identity: new machine-id and new SSH host keys"
  rm -f /etc/machine-id /var/lib/dbus/machine-id
  systemd-machine-id-setup
  rm -f /etc/ssh/ssh_host_*
  ssh-keygen -A
  systemctl restart ssh
  touch "$MARK"
else
  echo "Identity already reset on this VM: skipping"
fi

say "Disabling cloud-init network configuration"
mkdir -p /etc/cloud/cloud.cfg.d
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
if [ -f /etc/netplan/50-cloud-init.yaml ]; then
  mkdir -p /root/netplan-backup
  mv /etc/netplan/50-cloud-init.yaml /root/netplan-backup/
  echo "50-cloud-init.yaml moved to /root/netplan-backup/"
fi

say "Installing /etc/netplan/50-lab.yaml"
install -m 600 -o root -g root "$SRC" /etc/netplan/50-lab.yaml
netplan generate

say "netplan try: check that the network works, then press ENTER within 120 s to keep it"
netplan try
echo
ip -br addr
ip route
echo "Done for $ROLE. Reboot once so that the new machine-id is used by DHCP:  sudo reboot"
