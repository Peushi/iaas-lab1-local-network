#!/usr/bin/env bash
# setup_web.sh — Lab 1: Nginx + UFW on the web server.
#
# Usage (inside web):  sudo bash setup_web.sh
# Prerequisite: netplan applied (10.10.1.10) and gw already routing (Internet access for apt).
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "ERROR: run with sudo." >&2; exit 1; }
say() { printf '\n==> %s\n' "$*"; }

say "Checking the address and the route to gw"
ip -4 addr show | grep -q '10\.10\.1\.10/24' || { echo "ERROR: 10.10.1.10 is not configured. Apply netplan first." >&2; exit 1; }
ping -c 1 -W 3 10.10.1.1 >/dev/null || { echo "ERROR: gw (10.10.1.1) does not answer." >&2; exit 1; }

say "Installing Nginx and the PostgreSQL client"
apt-get update -qq
apt-get install -y nginx postgresql-client curl

say "Publishing a test page"
cat > /var/www/html/index.html <<HTML
<!doctype html><html><head><meta charset="utf-8"><title>Lab 1 web</title></head>
<body><h1>Lab 1 — web server (DMZ)</h1>
<p>Host: $(hostname) — address: 10.10.1.10</p>
<p>If you read this from your laptop, DNAT on gw works.</p></body></html>
HTML
systemctl enable --now nginx

say "UFW rules (default deny incoming)"
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing
ufw allow from 10.10.1.1 to any port 22 proto tcp comment "SSH via bastion gw"
ufw allow 80/tcp comment "HTTP (published by gw DNAT)"
# Temporary access through the setup host-only NIC: delete it in part d.
ufw allow from 192.168.56.0/24 to any port 22 proto tcp comment "TEMPORARY"
ufw --force enable
ufw status numbered

cat <<'MSG'

web is ready. Test from the web VM:   curl -I http://localhost
Part d: delete the rule "TEMPORARY" with:  sudo ufw status numbered   then   sudo ufw delete <number>
MSG
