#!/usr/bin/env bash
# setup_db.sh — Lab 1: PostgreSQL + UFW on the database server.
#
# Usage (inside db):  sudo bash setup_db.sh '<password>'
#         or:         sudo bash setup_db.sh           (the password is asked, not displayed)
# NEVER commit the password to Git.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "ERROR: run with sudo." >&2; exit 1; }
say() { printf '\n==> %s\n' "$*"; }

DB_USER="labuser"; DB_NAME="labdb"; DB_IP="10.10.2.10"; WEB_IP="10.10.1.10"; GW_IP="10.10.2.1"

PASS="${1:-}"
if [ -z "$PASS" ]; then read -r -s -p "Password for PostgreSQL user $DB_USER: " PASS; echo; fi
[ "${#PASS}" -ge 12 ] || { echo "ERROR: choose a strong password (12 characters minimum)." >&2; exit 1; }

say "Checking the address and the route to gw"
ip -4 addr show | grep -q "${DB_IP//./\\.}/24" || { echo "ERROR: $DB_IP is not configured. Apply netplan first." >&2; exit 1; }
ping -c 1 -W 3 "$GW_IP" >/dev/null || { echo "ERROR: gw ($GW_IP) does not answer." >&2; exit 1; }

say "Installing PostgreSQL"
apt-get update -qq
apt-get install -y postgresql
PGVER="$(ls /etc/postgresql | sort -V | tail -n1)"
PGCONF="/etc/postgresql/$PGVER/main"

say "Layer 1 — PostgreSQL listens on localhost and on $DB_IP only"
echo "listen_addresses = 'localhost,$DB_IP'" > "$PGCONF/conf.d/lab1.conf"

say "Layer 2 — pg_hba.conf accepts only $DB_USER on $DB_NAME from $WEB_IP"
HBA_LINE="host    $DB_NAME    $DB_USER    $WEB_IP/32    scram-sha-256"
grep -qF "$HBA_LINE" "$PGCONF/pg_hba.conf" || echo "$HBA_LINE" >> "$PGCONF/pg_hba.conf"
systemctl restart postgresql

say "Creating the role and the database"
if [ "$(sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='$DB_USER'")" = "1" ]; then
  sudo -u postgres psql -v ON_ERROR_STOP=1 --set=pw="$PASS" <<SQL
ALTER ROLE $DB_USER LOGIN PASSWORD :'pw';
SQL
else
  sudo -u postgres psql -v ON_ERROR_STOP=1 --set=pw="$PASS" <<SQL
CREATE ROLE $DB_USER LOGIN PASSWORD :'pw';
SQL
fi
if [ "$(sudo -u postgres psql -tAc "SELECT 1 FROM pg_database WHERE datname='$DB_NAME'")" != "1" ]; then
  sudo -u postgres createdb -O "$DB_USER" "$DB_NAME"
fi

say "Layer 3 — UFW: default deny, PostgreSQL from web only, SSH from the bastion only"
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing
ufw allow from "$GW_IP" to any port 22 proto tcp comment "SSH via bastion gw"
ufw allow from "$WEB_IP" to any port 5432 proto tcp comment "PostgreSQL from web only"
# Temporary access through the setup host-only NIC: delete it in part d.
ufw allow from 192.168.56.0/24 to any port 22 proto tcp comment "TEMPORARY"
ufw --force enable
ufw status numbered

say "Listening sockets"
ss -tlnp | grep -E '5432|State' || true

cat <<MSG

db is ready. Test FROM THE WEB VM:
  PGPASSWORD='<password>' psql -h $DB_IP -U $DB_USER -d $DB_NAME -c 'select now();'
Part d: delete the rule "TEMPORARY" (sudo ufw status numbered, then sudo ufw delete <number>).
MSG
