#!/usr/bin/env bash
# create_lab_vms.sh — Lab 1: create the three lab VMs (gw, web, db) with VBoxManage.
#
# Usage (on the HOST, with ubuntu-base powered OFF):
#   bash create_lab_vms.sh
#
# Optional overrides: BASE=ubuntu-base  SNAP=lab1-base  RAM_MB=1024  CPUS=1
#
# What it does:
#   1. takes the snapshot lab1-base of the base VM (if it does not exist yet)
#   2. creates three LINKED clones: gw, web, db
#   3. wires the adapters:
#        gw  : NIC1 NAT | NIC2 host-only | NIC3 internal lab-dmz | NIC4 internal lab-back
#        web : NIC1 internal lab-dmz  | NIC2 host-only (TEMPORARY, removed in part d)
#        db  : NIC1 internal lab-back | NIC2 host-only (TEMPORARY, removed in part d)
# It does NOT start the VMs.
set -euo pipefail

BASE="${BASE:-ubuntu-base}"
SNAP="${SNAP:-lab1-base}"
RAM_MB="${RAM_MB:-1024}"
CPUS="${CPUS:-1}"

say() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# --- Locate VBoxManage (also Git Bash / WSL on Windows, macOS) --------------
if ! command -v VBoxManage >/dev/null 2>&1; then
  for d in "/c/Program Files/Oracle/VirtualBox" "/mnt/c/Program Files/Oracle/VirtualBox" \
           "/Applications/VirtualBox.app/Contents/MacOS"; do
    if [ -x "$d/VBoxManage" ] || [ -x "$d/VBoxManage.exe" ]; then PATH="$PATH:$d"; break; fi
  done
fi
command -v VBoxManage >/dev/null 2>&1 || die "VBoxManage not found. Install VirtualBox / add it to your PATH."

# --- Checks ------------------------------------------------------------------
say "Checking prerequisites"
VBoxManage list vms | grep -q "\"$BASE\"" || die "Base VM '$BASE' not found. Finish Lab 0 first."
STATE="$(VBoxManage showvminfo "$BASE" --machinereadable | sed -n 's/^VMState="\(.*\)"/\1/p' | tr -d '\r')"
[ "$STATE" = "poweroff" ] || [ "$STATE" = "aborted" ] || die "'$BASE' is '$STATE'. Shut it down cleanly first (VBoxManage controlvm $BASE acpipowerbutton)."
for vm in gw web db; do
  if VBoxManage list vms | grep -q "\"$vm\""; then
    die "A VM named '$vm' already exists. Run: bash teardown.sh --delete   (or delete it in VirtualBox)."
  fi
done
HOSTONLY_IF="$(VBoxManage list hostonlyifs | sed -n 's/^Name: *//p' | head -n1 | tr -d '\r')"
[ -n "$HOSTONLY_IF" ] || die "No host-only network found. Create one in File > Tools > Network Manager (see Lab 0)."
echo "Base VM            : $BASE"
echo "Host-only interface: $HOSTONLY_IF   (check its range with: VBoxManage list hostonlyifs)"

# --- 1. Snapshot of the base VM ---------------------------------------------
say "Snapshot '$SNAP' of $BASE"
if VBoxManage snapshot "$BASE" list 2>/dev/null | grep -q "Name: $SNAP "; then
  echo "Snapshot $SNAP already exists: reusing it"
else
  VBoxManage snapshot "$BASE" take "$SNAP" --description "Base for Lab 1 linked clones"
fi

# --- 2. Linked clones --------------------------------------------------------
say "Creating linked clones (fast, small disks)"
for vm in gw web db; do
  VBoxManage clonevm "$BASE" --snapshot "$SNAP" --options link --name "$vm" --register >/dev/null
  # The base VM has an SSH port-forwarding rule (2222): remove it to avoid conflicts.
  VBoxManage modifyvm "$vm" --natpf1 delete ssh 2>/dev/null || true
  VBoxManage modifyvm "$vm" --memory "$RAM_MB" --cpus "$CPUS"
  echo "  created $vm"
done

# --- 3. Adapters --------------------------------------------------------------
say "Wiring the network adapters"
# gw: NAT + host-only + two internal networks
VBoxManage modifyvm gw \
  --nic1 nat \
  --nic2 hostonly --hostonlyadapter2 "$HOSTONLY_IF" \
  --nic3 intnet --intnet3 lab-dmz \
  --nic4 intnet --intnet4 lab-back
# web / db: one internal network + a TEMPORARY host-only adapter (for the first configuration)
VBoxManage modifyvm web --nic1 intnet --intnet1 lab-dmz  --nic2 hostonly --hostonlyadapter2 "$HOSTONLY_IF"
VBoxManage modifyvm db  --nic1 intnet --intnet1 lab-back --nic2 hostonly --hostonlyadapter2 "$HOSTONLY_IF"

# --- Summary -----------------------------------------------------------------
say "Adapters of each VM"
for vm in gw web db; do
  echo "--- $vm"
  VBoxManage showvminfo "$vm" --machinereadable | grep -E '^(nic[0-9]|intnet[0-9]|hostonlyadapter[0-9])=' | grep -v '"none"' || true
done

cat <<MSG

Done. Next steps (see README.md):
  - start ONE VM at a time (clones share the same machine-id, DHCP could give them the same IP)
  - copy the files into the VM, then run netplan/install_netplan.sh <role> from the VM console
MSG
