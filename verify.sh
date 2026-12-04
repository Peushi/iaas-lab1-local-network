#!/usr/bin/env bash
# verify.sh — Lab 1: prove the design (allowed AND blocked flows).
#
# Usage (on the HOST, after part d: temporary NICs and rules removed, ssh_config installed):
#   bash verify.sh | tee verify_output.txt
#
# 4 flows must WORK, 4 flows must FAIL. A blocked flow must TIME OUT
# (a timeout means the packet was silently dropped by a firewall).
# Exit code: 0 = everything as expected, 1 = at least one unexpected result.
set -uo pipefail

GW_HOSTONLY_IP="${GW_HOSTONLY_IP:-192.168.56.10}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new)
PASS_N=0; FAIL_N=0; WARN_N=0

ok()   { printf '  [PASS] %s\n' "$*"; PASS_N=$((PASS_N+1)); }
bad()  { printf '  [FAIL] %s\n' "$*"; FAIL_N=$((FAIL_N+1)); }
warn() { printf '  [WARN] %s\n' "$*"; WARN_N=$((WARN_N+1)); }

# allowed <label> <command...>  : the command must succeed
allowed() {
  local label="$1"; shift
  local out; out="$("$@" 2>&1)"; local rc=$?
  if [ $rc -eq 0 ]; then ok "ALLOWED  $label"; else bad "ALLOWED  $label (rc=$rc) -> $(echo "$out" | tail -n1)"; fi
}
# blocked <label> <command...>  : the command must fail, ideally by a timeout
blocked() {
  local label="$1"; shift
  local out; out="$("$@" 2>&1)"; local rc=$?
  if [ $rc -eq 0 ]; then
    bad "BLOCKED  $label — it WORKED but it must be blocked!"
  elif echo "$out" | grep -qiE 'timed out|timeout|Operation timed out'; then
    ok "BLOCKED  $label — timed out (dropped by a firewall)"
  else
    warn "BLOCKED  $label — failed but NOT by a timeout: $(echo "$out" | tail -n1)"
  fi
}

echo "== verify.sh — $(date '+%Y-%m-%d %H:%M:%S') =="
echo
echo "Precondition"
if ssh "${SSH_OPTS[@]}" lab-gw true >/dev/null 2>&1; then ok "ssh lab-gw works (key + host-only)"; else
  bad "cannot reach lab-gw: check that gw is running, ~/.ssh/config (ssh_config.example) and the key"; echo; echo "Stopping: nothing else can be tested."; exit 1; fi

echo
echo "Flows that must WORK"
allowed "A1 host -> web:80 through gw (DNAT)"   curl -sS -m 6 -o /dev/null -f "http://$GW_HOSTONLY_IP/"
allowed "A2 host -> web SSH through the bastion" ssh "${SSH_OPTS[@]}" lab-web true
allowed "A3 web -> db:5432 (PostgreSQL)"          ssh "${SSH_OPTS[@]}" lab-web "nc -vz -w 3 10.10.2.10 5432"
allowed "A4 db -> Internet through gw (NAT)"      ssh "${SSH_OPTS[@]}" lab-db  "curl -sS -m 8 -o /dev/null -f https://example.com"

echo
echo "Flows that must FAIL (timeout expected)"
blocked "B1 host -> db:22 directly (no route)"        ssh -F /dev/null -o BatchMode=yes -o ConnectTimeout=5 ubuntu@10.10.2.10 true
blocked "B2 web -> db:22 (SSH only from the bastion)" ssh "${SSH_OPTS[@]}" lab-web "nc -vz -w 3 10.10.2.10 22"
blocked "B3 gw -> db:5432 (only web may connect)"     ssh "${SSH_OPTS[@]}" lab-gw  "nc -vz -w 3 10.10.2.10 5432"
blocked "B4 db -> web:80 (back -> dmz is not allowed)" ssh "${SSH_OPTS[@]}" lab-db  "nc -vz -w 3 10.10.1.10 80"

echo
echo "Result: $PASS_N passed, $FAIL_N failed, $WARN_N warning(s)"
[ "$WARN_N" -gt 0 ] && echo "A warning = blocked, but not by a timeout: find out why (explain it in the report)."
[ "$FAIL_N" -eq 0 ]
