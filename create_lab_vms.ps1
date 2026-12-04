# create_lab_vms.ps1 - PowerShell version of create_lab_vms.sh (same steps, for Windows without bash)
# Usage (on the HOST, ubuntu-base powered OFF):  powershell -ExecutionPolicy Bypass -File .\create_lab_vms.ps1
$ErrorActionPreference = "Continue"
$vbox = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
$BASE = "ubuntu-base"; $SNAP = "lab1-base"; $RAM = 1024; $CPUS = 1

Write-Host "`n==> Checking prerequisites"
$state = (& $vbox showvminfo $BASE --machinereadable | Select-String '^VMState=').ToString().Split('"')[1]
if ($state -ne "poweroff" -and $state -ne "aborted") { throw "$BASE is '$state'. Shut it down first." }
$vms = & $vbox list vms
foreach ($vm in "gw","web","db") { if ($vms -match "`"$vm`"") { throw "A VM named '$vm' already exists." } }
$hostonly = ((& $vbox list hostonlyifs | Select-String '^Name:') | Select-Object -First 1).ToString() -replace '^Name:\s*',''
Write-Host "Base VM            : $BASE"
Write-Host "Host-only interface: $hostonly"

Write-Host "`n==> Snapshot '$SNAP' of $BASE"
$snaps = & $vbox snapshot $BASE list 2>$null
if ($snaps -match "Name: $SNAP ") { Write-Host "Snapshot $SNAP already exists: reusing it" }
else { & $vbox snapshot $BASE take $SNAP --description "Base for Lab 1 linked clones" }

Write-Host "`n==> Creating linked clones"
foreach ($vm in "gw","web","db") {
  & $vbox clonevm $BASE --snapshot $SNAP --options link --name $vm --register | Out-Null
  & $vbox modifyvm $vm --natpf1 delete ssh 2>$null
  & $vbox modifyvm $vm --memory $RAM --cpus $CPUS
  Write-Host "  created $vm"
}

Write-Host "`n==> Wiring the network adapters"
& $vbox modifyvm gw --nic1 nat --nic2 hostonly --hostonlyadapter2 $hostonly --nic3 intnet --intnet3 lab-dmz --nic4 intnet --intnet4 lab-back
& $vbox modifyvm web --nic1 intnet --intnet1 lab-dmz  --nic2 hostonly --hostonlyadapter2 $hostonly
& $vbox modifyvm db  --nic1 intnet --intnet1 lab-back --nic2 hostonly --hostonlyadapter2 $hostonly

Write-Host "`n==> Adapters of each VM"
foreach ($vm in "gw","web","db") {
  Write-Host "--- $vm"
  & $vbox showvminfo $vm --machinereadable | Select-String '^(nic[0-9]|intnet[0-9]|hostonlyadapter[0-9])=' | Where-Object { $_ -notmatch '"none"' }
}
Write-Host "`nDone. Start ONE VM at a time (gw first)."
