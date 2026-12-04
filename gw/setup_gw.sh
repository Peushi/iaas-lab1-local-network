#!/usr/bin/env bash
# setup_gw.sh — Lab 1: turn gw into a router (forwarding + nftables).
#
# Usage (inside gw):  sudo bash setup_gw.sh
# Prerequisite: netplan/install_netplan.sh gw already applied; gw can reach the Internet.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "ERROR: run with sudo." >&2; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"
say() { printf '\n==> %s\n' "$*"; }

say "Checking the interfaces"
for nic in enp0s3 enp0s8 enp0s9 enp0s10; do
  ip -4 -br addr show "$nic" >/dev/null 2>&1 || { echo "ERROR: interface $nic not found. Edit gw/nftables.conf with your interface names." >&2; exit 1; }
done
ip -br addr

say "Installing packages (nftables, conntrack)"
apt-get update -qq
apt-get install -y nftables conntrack

say "Making sure UFW does not manage gw (do not mix UFW and raw nftables)"
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
  ufw disable
fi

say "Enabling IP forwarding (persistent)"
echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/99-forward.conf
sysctl --system >/dev/null
echo "net.ipv4.ip_forward = $(sysctl -n net.ipv4.ip_forward)"

say "Loading nftables.conf"
[ -f /etc/nftables.conf ] && cp -n /etc/nftables.conf /etc/nftables.conf.orig
install -m 644 "$HERE/nftables.conf" /etc/nftables.conf
nft -c -f /etc/nftables.conf
nft -f /etc/nftables.conf
systemctl enable nftables >/dev/null 2>&1

say "Active ruleset"
nft list ruleset

cat <<'MSG'

gw is configured. Read each rule and explain it in one line (report).
Useful checks:
  sudo nft list ruleset          sudo conntrack -L          sysctl net.ipv4.ip_forward
MSG
