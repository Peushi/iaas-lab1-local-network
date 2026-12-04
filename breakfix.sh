#!/usr/bin/env bash
# breakfix.sh - Lab 1 part d(c): break and fix three faults, with diagnosis and proof.
# Usage (on the HOST, Git Bash, after verify.sh passes):
#   bash breakfix.sh 2>&1 | tee breakfix_output.txt
# The sudo password of the VMs is asked a few times (once per SSH session).
set -uo pipefail
SSH="ssh -o ConnectTimeout=5"
hr(){ printf '\n==================== %s ====================\n' "$*"; }
step(){ printf '\n--- %s\n' "$*"; }
pgtest(){ $SSH lab-web 'nc -vz -w 3 10.10.2.10 5432' 2>&1 | tail -n1; }

echo "== breakfix.sh - $(date '+%Y-%m-%d %H:%M:%S') =="

hr "Fault 1: wrong default gateway on web"
$SSH -t lab-web '
echo "--- before"; ip route | grep default
echo "--- BREAK: default via 10.10.1.99 (wrong gateway)"
sudo ip route replace default via 10.10.1.99 dev enp0s3
ip route | grep default
echo "--- symptom: web cannot reach the Internet"
curl -sS -m 5 -o /dev/null -w "%{http_code}\n" https://example.com || echo "FAIL: no Internet"
echo "--- diagnosis: the gateway in the route does not answer, gw (10.10.1.1) does"
ping -c 1 -W 2 10.10.1.99 >/dev/null && echo "10.10.1.99 answers" || echo "10.10.1.99 does NOT answer (no such host)"
ping -c 1 -W 2 10.10.1.1  >/dev/null && echo "10.10.1.1 (gw) answers"
echo "--- FIX: default via 10.10.1.1 (as in /etc/netplan/50-lab.yaml)"
sudo ip route replace default via 10.10.1.1 dev enp0s3
ip route | grep default
curl -sS -m 8 -o /dev/null -w "after fix: HTTP %{http_code}\n" https://example.com
'

hr "Fault 2: forward rule web -> db 5432 missing on gw"
step "test before: web -> db:5432"; pgtest
$SSH -t lab-gw '
h=$(sudo nft -a list chain inet filter forward | grep "web -> db" | sed -n "s/.*# handle \([0-9]*\).*/\1/p")
echo "--- BREAK: delete forward rule handle $h"
sudo nft delete rule inet filter forward handle "$h"
sudo nft list chain inet filter forward
'
step "symptom: web -> db:5432"; pgtest
$SSH -t lab-gw '
echo "--- diagnosis: no rule allows 5432 any more, and the policy-drop counter grows"
sudo nft list chain inet filter forward | grep -c 5432 | sed "s/^/rules mentioning 5432: /"
sudo nft list chain inet filter forward | grep "dropped by policy"
echo "--- FIX: reload the reference ruleset"
sudo nft -f /etc/nftables.conf
sudo nft list chain inet filter forward | grep 5432
'
step "after fix: web -> db:5432"; pgtest

hr "Fault 3: UFW rule on db with a wrong source"
$SSH -t lab-db '
echo "--- BREAK: 5432 allowed from 10.10.1.11 instead of 10.10.1.10"
sudo ufw delete allow from 10.10.1.10 to any port 5432 proto tcp
sudo ufw allow from 10.10.1.11 to any port 5432 proto tcp comment "BROKEN wrong source"
sudo ufw status numbered
'
step "symptom: web -> db:5432"; pgtest
$SSH -t lab-db '
echo "--- diagnosis: the source in the rule is not the address of web; UFW logs the block"
sudo ufw status numbered
sudo journalctl -k --since "-3 min" --no-pager | grep "UFW BLOCK" | grep "DPT=5432" | tail -n 2
echo "--- FIX: rule from 10.10.1.10 only"
sudo ufw delete allow from 10.10.1.11 to any port 5432 proto tcp
sudo ufw allow from 10.10.1.10 to any port 5432 proto tcp comment "PostgreSQL from web only"
sudo ufw status numbered
'
step "after fix: web -> db:5432"; pgtest

hr "Final check"
echo "Run: bash verify.sh  (everything must pass again)"
