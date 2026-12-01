# VPN Gateway Build (Environment A) — Progress Summary

## Challenges

- **VLAN tagging bug in libvirt hook script**: the `vpn-gateway` case block was copy-pasted from `target1` and pointed at `target1-eth0` instead of `vpngw-eth0`, silently re-tagging the wrong VM's tap on every start
- **OPT2 had no firewall pass rules initially**: OPT2 was created early in the project but never actually used until the VPN gateway install, so it inherited OPNsense's default-deny with nothing configured, blocking the Debian installer's mirror access
- **sudo authentication failures** during initial VLAN tagging commands (resolved, cause not fully confirmed, likely Caps Lock)
- **Encrypted server private key stalled the systemd service**: `systemd-ask-password` has no TTY under a service unit, so the OpenVPN server process hung indefinitely waiting for a passphrase it could never receive; fixed via an `askpass` file with locked-down permissions
- **openvpn3 CLI tooling gave no diagnostic output on failure**: sessions were created then silently vanished from `sessions-list` with no error, traced eventually to running `openvpn3` under `sudo`, which breaks its D-Bus/PolicyKit session context
- **Documented OpenVPN 3 core bug**: OpenVPN 3 core (used by `openvpn3-linux`, OpenVPN Connect, etc.) fails to parse PKCS8-encrypted private keys (`PKey::parse_pem` / `bad decrypt` / `PKCS12 cipherfinal error`), confirmed via multiple independent OpenVPN forum reports and OpenVPN Inc.'s own support staff, whose documented workaround is to use an unencrypted key with OpenVPN 3 core clients specifically
- **Recurring NAT rule mistake**: Destination field must be set to "WAN address," not a typed internal IP, or the rule never matches inbound WAN traffic (repeated across bastion, RDP, and OpenVPN NAT rules)
- **`ip_forward=1` alone was insufficient** for routing VPN clients into VLAN200; Debian's default `iptables` FORWARD chain policy is DROP, and no forwarding or NAT/masquerade rules existed yet
- **iptables not installed by default** on the minimal Debian server build (SSH + standard utilities only)
- **Confirmation bias risk identified and corrected**: originally planned to keep target2 headless-only (matching target1) for symmetry, but recognized this would artificially constrain the VPN environment to look like the bastion environment, undermining an unbiased blast-radius comparison; revised to give target2 a full desktop/RDP surface plus Neovim, so the blast-radius result is measured rather than engineered
- **nvim-rpc service not running after setup**: initial remote connection attempt from `traes-pc` returned "connection refused" on port 6789, despite the tunnel and routing fix working correctly (proven by the refusal itself, rather than a timeout/unreachable). Root cause traced to the systemd user service either not surviving `loginctl enable-linger` being applied after the fact, or not having been restarted since
- **Alpine splits `nmap` and its scripting engine into separate packages**: `apk add nmap` alone installs the scanner binary but not `nse_main.lua` or the NSE script engine, causing `-sV`/`-O` scans to fail immediately with "could not locate nse_main.lua"; required a separate `apk add nmap-scripts`. Same category of issue as the earlier missing `iptables` package — Alpine's minimal packaging splits apart things other distros bundle by default

## Methodology

- Built `vpn-gateway` VM on VLAN200 following the same pattern as `bastion`/`target1` (pinned tap name, VLAN access-port tagging, libvirt hook script entry)
- Added explicit OPT2 firewall isolation rules mirroring OPT1's logic: block to VLAN100, block to LAN, pass-any-out (rules ordered top to bottom, isolation rules above the pass rule)
- Installed OpenVPN + easy-rsa; built full PKI (CA, server cert, DH params, `ta.key`, client cert)
- Deliberately generated the **server** private key with a passphrase (not `nopass`) to reflect realistic production key handling, using an `askpass` file to allow unattended service start
- Wrote `server.conf`: UDP/1194, `tun`, AES-256-CBC/SHA256, tunnel subnet `10.8.0.0/24` (distinct from the VLAN200 `192.168.200.0/24` subnet to avoid collision), pushed route to `192.168.200.0/24`
- Added WAN NAT forwards for SSH (bastion, vpnserver), RDP (target2), and OpenVPN (UDP 1194 → vpnserver), verifying each associated filter rule via `pfctl -vvsr`
- Built `target2` VM on VLAN200: XFCE desktop + `xrdp` (with `ssl-cert` group fix), plus Neovim running headless as a systemd user service with `loginctl enable-linger`, matching `target1`'s RPC setup for protocol-overhead symmetry
- Clarified the two distinct purposes served by target2's setup: the `nvim-rpc` service on port 6789 exists to make the blast-radius `nc -zv` port checks meaningful (a discrete named service directly comparable to the bastion's single `PermitOpen` target), while RDP reflects a realistic human access pattern (tunnel in, then RDP to a specific machine) — the two aren't redundant, they answer different parts of the evaluation
- Locked the RDP session on target2 to open directly into Neovim rather than a full XFCE desktop, via a custom `~/.xsession` launching a maximized terminal running `nvim`; mirrors the bastion's single-purpose access restriction at the workflow level, while the network-layer blast-radius contrast (VPN reaching multiple ports/services vs. bastion's `PermitOpen` restriction) still holds independently
- Planned decoy Alpine VMs (2 per VLAN) to give both VLANs symmetric "other business hosts," keeping the bastion-vs-VPN blast-radius comparison balanced rather than testing "bigger network vs smaller network"
- Planned a dedicated `netmapper` Alpine VM with three NICs (VLAN100, VLAN200, and `br-wan`) to run a real `nmap` scan across the full topology including `traes-pc` and OPNsense's WAN side, exporting XML for a custom Python graphing tool; explicitly flagged this VM as a dual-homed exception, excluded from blast-radius evidence since it deliberately bypasses OPNsense's routing/firewall boundaries
- Diagnosed and fixed the client `.ovpn` config by rebuilding it programmatically from the raw cert/key files (`cat`-based concatenation) rather than manual paste, eliminating transcription corruption as a variable
- Traced the client key parse failure to the documented OpenVPN 3 core limitation (see Challenges); decided to strip the passphrase from the **client** key specifically as a scoped, documented tooling-compatibility workaround, while keeping the server key encrypted
- Confirmed the tunnel itself connects successfully (`traes-pc` ↔ `vpnserver` over `10.8.0.0/24`), then diagnosed that reachability into VLAN200 beyond `vpnserver` required explicit `iptables` FORWARD and POSTROUTING MASQUERADE rules, not just `ip_forward=1`
- Currently finishing: installing `iptables`, adding forwarding/NAT rules on `vpnserver`, and re-testing reachability to `target2`
- Deployed 4 decoy Alpine VMs (`decoy100-a`/`decoy100-b` on VLAN100, `decoy200-a`/`decoy200-b` on VLAN200), each running `sshd` as a real discoverable service, keeping both VLANs symmetrically populated for an unbiased blast-radius comparison
- Deployed `netmapper`, a 3-NIC Alpine VM (VLAN100, VLAN200, and `br-wan`) with `nmap` + `nmap-scripts`, to run a full topology scan covering the home LAN (including `traes-pc` and OPNsense's WAN IP), VLAN100, and VLAN200, exporting results as XML for a custom Python graphing tool; flagged as a dual-homed exception excluded from blast-radius evidence
- Configured hostname resolution for the topology scan: added Host Overrides in OPNsense's Unbound DNS for every internal VM, enabling `-R` (forced reverse-DNS) in the nmap scan so the graphing tool receives real hostnames instead of bare IPs
- Scoped the topology scan to `192.168.0.135` (traes-pc's static IP) instead of the full home `/24`, plus both internal VLANs, and added `-T3 --max-rate 100` rate limiting, after an earlier full-home-network scan saturated household WiFi badly enough to require cancellation
- Automated an unattended overnight run to avoid repeating the WiFi congestion problem while people are home/awake: a separate always-on VPN server (not part of the lab topology) sends a Wake-on-LAN packet to `traes-pc` at 6:25 EDT via an `at` job; the host's `virsh start` sequence for OPNsense and all lab VMs is scheduled via `at` for 6:30 EDT (OPNsense given a 30-second head start before dependent VMs); the full nmap scan is scheduled via cron on `netmapper` itself for 6:45 EDT (~15 minute buffer for full VM boot), rather than triggered remotely from the host, since the host has no reachable interface on either internal VLAN
- Fixed `netmapper`'s system clock during scheduling setup: Alpine's default install used a fixed-offset `EST` zone rather than DST-aware `America/New_York`, which would have fired the cron job an hour later than intended; corrected via `setup-timezone` and added `chrony` for ongoing NTP sync (previously no NTP client was running at all)
- Environment A (VPN) build is now complete end to end: gateway, target2 (desktop + RDP locked to Neovim + headless RPC service), decoy hosts, topology mapper, and a scheduled unattended scan. Next phase is executing the actual benchmark test matrix (baseline, SSH-tunneled, VPN-tunneled; TCP/UDP; single/multi-stream; 5-10 trials per condition) as defined in the agreed methodology

## Verification Commands (proof of correct configuration)

### VLAN tagging correctness (survives reboot)
```bash
bridge vlan show vpngw-eth0
bridge vlan show target2-eth0
virsh destroy vpn-gateway && virsh start vpn-gateway && bridge vlan show vpngw-eth0
```

### OPNsense firewall/NAT rules actually applied
```bash
pfctl -vvsr
grep -A1 blockpriv /conf/config.xml
grep -A3 opt2 /conf/config.xml
```

### OpenVPN server service running and listening
```bash
systemctl status openvpn-server@server
ss -ulnp | grep 1194
```

### target2 services running
```bash
systemctl status ssh
systemctl status xrdp
ss -tlnp | grep 3389
systemctl --user status nvim-rpc.service
ss -tlnp | grep 6789
```

### VPN tunnel established
```bash
openvpn3 sessions-list
ip a            # tun interface with 10.8.0.x address
ip route        # 192.168.200.0/24 routed via tun
```

### Reachability / blast-radius proof (VPN side, full L3)
```bash
ping -c 3 192.168.200.1
ping -c 3 192.168.200.140
ping -c 3 192.168.200.145
nc -zv 192.168.200.145 6789
nc -zv 192.168.200.145 22
nc -zv 192.168.200.145 3389
```

### Locked-RDP workflow proof (target2 opens directly into Neovim, no desktop)
```bash
# from traes-pc, after VPN tunnel is up:
xfreerdp /v:192.168.200.145 /u:<user> /p:<password>
# expected result: session opens directly into a maximized terminal running
# Neovim, no XFCE panel/desktop visible; closing nvim ends the RDP session

# on target2, confirm the custom session file is in place:
cat ~/.xsession
```

### Forwarding/NAT rules on vpnserver (once fix is complete)
```bash
iptables -L FORWARD -v -n
iptables -t nat -L POSTROUTING -v -n
```

### Decoy hosts and full topology scan
```bash
# each decoy VM: confirm SSH is a real discoverable service
ssh <decoy-ip> -o ConnectTimeout=3

# netmapper: confirm VLAN tagging on both internal NICs
bridge vlan show netmap-eth0
bridge vlan show netmap-eth1

# netmapper: confirm the third NIC landed a real home-LAN address
ip a    # eth2 should show a 192.168.0.x address via DHCP on br-wan

# confirm reverse DNS resolves before relying on -R in the real scan
nslookup 192.168.100.135 192.168.100.1   # expect bastion.lab.local

# netmapper: full topology scan (manual run)
nmap -sV -O -R --dns-servers 192.168.100.1,192.168.200.1 -T3 --max-rate 100 \
  -oX /root/network_scan.xml 192.168.0.135 192.168.100.0/24 192.168.200.0/24
```

### Scheduled overnight automation (WOL, VM start, scan)
```bash
# on the separate VPN server: confirm WOL job is queued for 6:25 EDT
atq
at -c <job-number>     # verify it actually calls wake_pc / wakeonlan with the right MAC

# on the host: confirm VM-start job is queued for 6:30 EDT
atq

# on netmapper: confirm clock is correct and NTP-synced before trusting the cron time
date                    # should show EDT, matching the host
chronyc tracking

# on netmapper: confirm crond is running and will survive reboot
rc-service crond status
rc-update show | grep crond

# on netmapper: confirm the one-time scan entry is correctly pinned to a single date
crontab -l | grep nmap
```

### Bastion-side contrast for the same blast-radius claim (already captured)
```bash
# forward to allowed port succeeds
ssh -J bastion -p 6789 ...

# forward to disallowed port refused
# ("administratively prohibited" from PermitOpen restriction)
```
