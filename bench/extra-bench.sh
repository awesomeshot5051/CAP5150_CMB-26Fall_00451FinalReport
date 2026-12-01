#!/usr/bin/env bash
# extra-bench.sh: UDP and latency measurements, same structure as tri-bench.sh.
# usage: ./extra-bench.sh udp|lat   (run as your normal user, not with sudo)
#   udp: iperf3 -s on target1 and target2, plus a UDP 5201 WAN forward to target1 (baseline only; SSH cannot carry UDP)
#   lat: socat TCP echo on port 5201 on target1 and target2 INSTEAD of iperf3 -s; rtt.py next to this script
set -u
MODE=${1:-}
case "$MODE" in
  udp|lat) ;;
  *) echo "usage: $0 udp|lat"; exit 1 ;;
esac

WAN=192.168.0.124
VPN_TARGET=192.168.200.135
BASTION_USER=tunnel
OVPN=target2.ovpn
SOCK=/tmp/bastion-bench.sock
LPORT=15201
TRIALS=6
IPERF="iperf3 --connect-timeout 5000"

HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE/.." || exit 1
[ -f "$OVPN" ] || { echo "Cannot find $OVPN in $(pwd)"; exit 1; }
[ "$MODE" = udp ] || [ -f "$HERE/rtt.py" ] || { echo "Cannot find $HERE/rtt.py"; exit 1; }
OUT=${OUT:-$HERE/results4-$MODE-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT/baseline" "$OUT/ssh" "$OUT/vpn"

SSH_UP=0
VPN_UP=0
cleanup() {
  if [ "$SSH_UP" = 1 ]; then ssh -S "$SOCK" -O exit "$BASTION_USER@$WAN" 2>/dev/null; SSH_UP=0; fi
  if [ "$VPN_UP" = 1 ]; then openvpn3 session-manage --disconnect --config "$OVPN" >/dev/null 2>&1; VPN_UP=0; fi
}
trap cleanup EXIT
trap 'echo; echo "Interrupted, cleaning up"; exit 130' INT TERM

usummary() {
  python3 - "$1" <<'PY'
import json, sys
e = json.load(open(sys.argv[1]))["end"]
r = e.get("sum_received")
if r:
    x = r
    rate = r["bits_per_second"] / 1e6
else:
    x = e["sum"]
    rate = x["bits_per_second"] / 1e6 * (1 - x.get("lost_percent", 0) / 100)
loss = x.get("lost_percent", e["sum"].get("lost_percent", 0))
jit = x.get("jitter_ms", e["sum"].get("jitter_ms", 0))
print("%7.1f Mbit/s recv, loss %.2f%%, jitter %.3f ms" % (rate, loss, jit))
PY
}

lsummary() {
  python3 - "$1" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
print("median %.3f ms, p95 %.3f ms" % (d["median_ms"], d["p95_ms"]))
PY
}

probe() {
  if [ "$MODE" = lat ]; then
    timeout 15 python3 "$HERE/rtt.py" "$1" "$2" 5 >/dev/null 2>&1
  else
    timeout 15 $IPERF -c "$1" -p "$2" -u -l 1200 -b 10M -t 1 >/dev/null 2>&1
  fi
}

run_one() {
  local label=$1 host=$2 port=$3 i=$4 cell name flags f
  if [ "$MODE" = lat ]; then
    f="$OUT/$label/lat-run$i.json"
    python3 "$HERE/rtt.py" "$host" "$port" 500 > "$f" 2>/dev/null
    printf '%-8s lat run %d: ' "$label" "$i"
    lsummary "$f" 2>/dev/null || echo "FAILED"
    sleep 2
    return
  fi
  for cell in "udp1g_fwd|-b 1G" "udp1g_rev|-b 1G -R" "udp100m_fwd|-b 100M"; do
    name=${cell%%|*}
    flags=${cell#*|}
    f="$OUT/$label/$name-run$i.json"
    $IPERF -c "$host" -p "$port" -t 10 -u -l 1200 $flags -J > "$f" 2>/dev/null
    printf '%-8s %-12s run %d: ' "$label" "$name" "$i"
    usummary "$f" 2>/dev/null || echo "FAILED"
    sleep 3
  done
}

vpn_route() { ip route | grep -q '^192.168.200.0/24'; }
wait_route() {
  for _ in $(seq 1 20); do
    if vpn_route; then [ "$1" = present ] && return 0
    else [ "$1" = absent ] && return 0; fi
    sleep 1
  done
  return 1
}

if vpn_route; then echo "The VPN looks connected. Disconnect it first (openvpn3 session-manage --disconnect --config $OVPN)."; exit 1; fi
if [ "$MODE" = lat ] && ss -ltn | grep -q ":$LPORT "; then echo "Port $LPORT is already in use. Close any old SSH tunnel first."; exit 1; fi

echo "== Phase 1: baseline$([ "$MODE" = lat ] && echo " and SSH"), VPN disconnected =="
echo "Preflight: baseline path"
probe "$WAN" 5201 || { echo "Baseline path failed. Check the 5201 forward and the target service for mode $MODE."; exit 1; }
if [ "$MODE" = lat ]; then
  echo "Opening SSH tunnel (enter the tunnel password once)"
  ssh -p 2222 -M -S "$SOCK" -fN -L "$LPORT:192.168.100.145:5201" "$BASTION_USER@$WAN" || exit 1
  SSH_UP=1
  echo "Preflight: SSH path"
  probe 127.0.0.1 "$LPORT" || { echo "SSH path failed."; exit 1; }
fi

for i in $(seq 1 $TRIALS); do
  run_one baseline "$WAN" 5201 "$i"
  if [ "$MODE" = lat ]; then run_one ssh 127.0.0.1 "$LPORT" "$i"; fi
done

if [ "$SSH_UP" = 1 ]; then ssh -S "$SOCK" -O exit "$BASTION_USER@$WAN" 2>/dev/null; SSH_UP=0; fi

echo "== Phase 2: OpenVPN =="
echo "Connecting VPN"
openvpn3 session-start --config "$OVPN" || { echo "VPN connect failed."; exit 1; }
VPN_UP=1
wait_route present || { echo "The VPN route did not appear."; exit 1; }
sleep 3
echo "Preflight: VPN path"
probe "$VPN_TARGET" 5201 || { echo "VPN path failed. Is the right service running on target2 for mode $MODE?"; exit 1; }

for i in $(seq 1 $TRIALS); do
  run_one vpn "$VPN_TARGET" 5201 "$i"
done

echo "Disconnecting VPN"
openvpn3 session-manage --disconnect --config "$OVPN" >/dev/null 2>&1
VPN_UP=0
wait_route absent
echo "Done. Results are in $OUT"
