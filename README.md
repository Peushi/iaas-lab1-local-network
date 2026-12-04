# Lab 1 — Build and secure a local multi-VM network

Everything here is free software (VirtualBox, Ubuntu, nftables, UFW, Nginx, PostgreSQL).
You need: the Lab 0 VM `ubuntu-base` (powered off, with its snapshot), about 3 GiB of free RAM,
and Internet access (for `apt`).

| File | Where to run it | Purpose |
|---|---|---|
| `create_lab_vms.sh` | **Host** | Snapshot `lab1-base`, linked clones `gw` `web` `db`, network adapters |
| `netplan/<role>.yaml` | copied in the VM | Static addresses of each VM |
| `netplan/install_netplan.sh <role>` | **VM console** | Hostname, unique machine-id / SSH host keys, netplan file, `netplan try` |
| `gw/setup_gw.sh` + `gw/nftables.conf` | **gw** | IP forwarding, nftables (forward policy drop, DNAT, masquerade) |
| `web/setup_web.sh` | **web** | Nginx + UFW |
| `db/setup_db.sh` | **db** | PostgreSQL (3 layers of protection) + UFW |
| `ssh_config.example` | **Host** | `lab-gw`, `lab-web`, `lab-db` with ProxyJump |
| `verify.sh` | **Host** | 4 allowed + 4 blocked flows (keep the output) |
| `teardown.sh` | **Host** | Power off (or delete) the lab VMs |

## Network plan

| Network | Range | Used by |
|---|---|---|
| NAT (VirtualBox) | 10.0.2.0/24 | gw `enp0s3` (DHCP, Internet) |
| Host-only | 192.168.56.0/24 | host `.1`, gw `enp0s8` `.10` (administration) |
| lab-dmz (internal) | 10.10.1.0/24 | gw `enp0s9` `.1`, web `.10` |
| lab-back (internal) | 10.10.2.0/24 | gw `enp0s10` `.1`, db `.10` |

Check your own host-only range first: `VBoxManage list hostonlyifs`. If it is not 192.168.56.0/24, adapt
`netplan/gw.yaml`, `nftables.conf` (`enp0s8` rules) and `ssh_config.example`.

## Order of work

### Part a — VMs and addresses
1. Shut down `ubuntu-base` cleanly, then on the host: `bash create_lab_vms.sh`
2. Start **one VM at a time** (clones share the same machine-id: two clones started together may get the same DHCP address). Start with `gw`, in the VirtualBox window.
3. In the VM console: `ip -br addr` shows the temporary host-only address (enp0s8, 192.168.56.x).
4. From the host, copy the files into that VM (use the address you just read):
   `scp -r netplan gw web db ubuntu@192.168.56.x:~/`
5. In the **VM console** (not over SSH, because the address changes): `sudo bash ~/netplan/install_netplan.sh gw`, then press ENTER at the `netplan try` question, then `sudo reboot`.
6. Repeat for `web` (role `web`) and `db` (role `db`).

### Part b — Router, NAT, names
1. On gw: `sudo bash ~/gw/setup_gw.sh` then `sudo nft list ruleset`
2. From web and db: `ip route`, `tracepath 1.1.1.1`, `curl -I https://example.com`. On gw: `sudo conntrack -L | grep -E '10\.10'`
3. Names: add lines such as `10.10.1.10 web.iaas.test` and `10.10.2.10 db.iaas.test` to `/etc/hosts` on the VMs that need them, then `getent hosts web.iaas.test`
   (the lab text may say `web.lab`: it works the same way, but `.test` is a reserved domain).

### Part c — Host firewalls
1. On web: `sudo bash ~/web/setup_web.sh`
2. On db: `sudo bash ~/db/setup_db.sh` (the password is asked; never write it in Git)
3. From web: `PGPASSWORD='<password>' psql -h 10.10.2.10 -U labuser -d labdb -c 'select now();'`
4. Fill the flow matrix (8 flows) **before** testing: Flow | Expected | Enforced by | Test command

### Part d — Isolation and checks
1. On web and db: `sudo ufw status numbered`, then `sudo ufw delete <number>` for the rule **TEMPORARY**. Power off web and db, remove their host-only adapter (VM settings, Network, Adapter 2), restart them.
2. On the host: `cat ssh_config.example >> ~/.ssh/config` then `bash verify.sh | tee verify_output.txt`
3. Break and fix in pairs (wrong gateway on web, missing forward rule, wrong UFW source on db).
4. End of session: `bash teardown.sh` (or `--delete`).

## Git hygiene
Commit scripts, netplan files, `nftables.conf`, UFW scripts, `ssh_config`, README. **Never commit** private keys, passwords, `.vdi` or `.vbox` files (`.gitignore` is provided).

## Quick troubleshooting
| Symptom | Check |
|---|---|
| `create_lab_vms.sh`: base VM not powered off | `VBoxManage controlvm ubuntu-base acpipowerbutton` |
| Interface names differ (`ens…`) | `ip -br link`, then edit the yaml and `nftables.conf` |
| web/db cannot reach the Internet | `ip route` (default via .1), gw: `sysctl net.ipv4.ip_forward`, `sudo nft list ruleset` |
| `apt` fails on web/db | DNS: `resolvectl status`; ping 1.1.1.1 first |
| DNAT test fails while the temporary NIC exists | Expected: web answers through its host-only NIC (asymmetric routing). Remove the NIC (part d) |
| Locked out of SSH | Use the VirtualBox console; check `ufw status` and `~/.ssh/authorized_keys` |
| `verify.sh`: WARN "not by a timeout" | The flow is blocked but another way (refused, no route): explain it in the report |
