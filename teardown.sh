#!/usr/bin/env bash
# teardown.sh — Lab 1: end of session.
#
# Usage (on the HOST):
#   bash teardown.sh            power off gw, web and db cleanly (keeps them)
#   bash teardown.sh --delete   power off, then DELETE gw, web, db and their disks
#                               (the base VM ubuntu-base and its snapshots are kept)
set -uo pipefail
MODE="${1:-}"
VMS="gw web db"
say() { printf '\n==> %s\n' "$*"; }

if ! command -v VBoxManage >/dev/null 2>&1; then
  for d in "/c/Program Files/Oracle/VirtualBox" "/mnt/c/Program Files/Oracle/VirtualBox" "/Applications/VirtualBox.app/Contents/MacOS"; do
    if [ -x "$d/VBoxManage" ] || [ -x "$d/VBoxManage.exe" ]; then PATH="$PATH:$d"; break; fi
  done
fi
command -v VBoxManage >/dev/null 2>&1 || { echo "ERROR: VBoxManage not found." >&2; exit 1; }

say "Clean shutdown of the running lab VMs"
for vm in $VMS; do
  if VBoxManage list runningvms | grep -q "\"$vm\""; then
    VBoxManage controlvm "$vm" acpipowerbutton && echo "  $vm: shutdown requested"
  fi
done
for i in $(seq 1 30); do
  still=""
  for vm in $VMS; do VBoxManage list runningvms | grep -q "\"$vm\"" && still="$still $vm"; done
  [ -z "$still" ] && break
  sleep 2
done
for vm in $VMS; do
  if VBoxManage list runningvms | grep -q "\"$vm\""; then
    echo "  $vm is still running: forcing power off"; VBoxManage controlvm "$vm" poweroff
  fi
done
sleep 2

if [ "$MODE" = "--delete" ]; then
  echo
  read -r -p "This DELETES gw, web, db and their disks. Type YES to continue: " ans
  [ "$ans" = "YES" ] || { echo "Cancelled."; exit 0; }
  for vm in $VMS; do
    if VBoxManage list vms | grep -q "\"$vm\""; then
      VBoxManage unregistervm "$vm" --delete && echo "  $vm deleted"
    fi
  done
  echo "Note: the snapshot lab1-base is still on ubuntu-base (delete it with: VBoxManage snapshot ubuntu-base delete lab1-base)."
else
  echo "VMs powered off. Use 'bash teardown.sh --delete' to remove them."
fi
