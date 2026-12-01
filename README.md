# OpenVPN vs OpenSSH bastion: security and performance comparison

Final project, Foundations of Computer Security and Privacy (UCF). Compares an OpenVPN gateway
(Environment A, VLAN 200) with an OpenSSH bastion using `PermitOpen` (Environment B, VLAN 100),
both as KVM VMs behind one OPNsense firewall.

## Layout
- `bench/`: benchmark and summary scripts (`tri-bench.sh`, `pair-bench.sh`, `extra-bench.sh`, `rtt.py`, `tri-summary.py`, `extra-summary.py`)
- `configs/`: OpenVPN server config, sshd tunnel-account config, PermitOpen line
- `results/`: raw per-trial JSON used in the report
- `docs/build-notes.md`: build log and challenges
- `paper/`: LaTeX source of the report

## Reproducing
1. Build the testbed (see `docs/build-notes.md`). Client is `traes-pc` on the WAN side, firewall WAN 192.168.0.124.
2. Start `iperf3 -s -p 5201` (and a `socat` echo for latency) on the target VM.
3. Run from `bench/`:
   - `./tri-bench.sh fwd|rev|p4` (baseline, SSH, then OpenVPN)
   - `./extra-bench.sh udp` and `./extra-bench.sh lat`
4. Summarize: `python3 -I tri-summary.py <results3-dirs>` and `python3 -I extra-summary.py results4-udp-* results4-lat-*`

Secrets (keys, `.ovpn` profiles, passphrase files, firewall `config.xml`) are intentionally not in this repo.
