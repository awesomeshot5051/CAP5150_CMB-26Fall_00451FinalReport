#!/usr/bin/env bash
# tri-bench.sh: baseline and SSH trials (VPN down), then OpenVPN trials (script connects and disconnects it).
# usage: ./tri-bench.sh fwd|rev|p4   (run as your normal user, not with sudo)
set -u
MODE=${1:-fwd}
case "$MODE" in
  fwd) FLAGS="" ;;
  rev) FLAGS="-R" ;;
  p4)  FLAGS="-P 4" ;;
  *) echo "usage: $0 fwd|rev|p4"; exit 1 ;;
esac
WAN=192.168.0.124
VPN_TARGET=192.168.200.135
BASTION_USER=awesomeshot5051
OVPN=target2.ovpn
SOCK=/tmp/bastion-bench.sock
LPORT=15201
TRIALS=6
IPERF="iperf3 --connect-timeout 5000"

HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE/.." || exit 1
[ -f "$OVPN" ] || { echo "Cannot find $OVPN in $(pwd)"; exit 1; }
OUT=${OUT:-$HERE/results3-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT/baseline" "$OUT/ssh" "$OUT/vpn"

SSH_UP=0
VPN_UP=0
cleanup() {
  if [ "$SSH_UP" = 1 ]; then ssh -S "$SOCK" -O exit "$BASTION_USER@$WAN" 2>/dev/null; SSH_UP=0; fi
  if [ "$VPN_UP" = 1 ]; then openvpn3 session-manage --disconnect --config "$OVPN" >/dev/null 2>&1; VPN_UP=0; fi
}
trap cleanup EXIT
trap 'echo; echo "Interrupted, cleaning up"; exit 130' INT TERM

summary() {
  python3 - "$1" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
e = d["end"]
recv = e["sum_received"] if "sum_received" in e else e["sum"]
sent = e.get("sum_sent", recv)
print("%7.1f Mbit/s recv, %4d retr" % (recv["bits_per_second"] / 1e6, sent.get("retransmits", 0)))
PY
}

run_one() {
  local label=$1 host=$2 port=$3 i=$4
  local f="$OUT/$label/$MODE-run$i.json"
  $IPERF -c "$host" -p "$port" -t 10 $FLAGS -J > "$f" 2>/dev/null
  printf '%-8s run %d: ' "$label" "$i"
  summary "$f" 2>/dev/null || echo "FAILED"
  sleep 5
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
if ss -ltn | grep -q ":$LPORT "; then echo "Port $LPORT is already in use. Close any old SSH tunnel first."; exit 1; fi

echo "== Phase 1: baseline and SSH, VPN disconnected =="
echo "Preflight: baseline path"
$IPERF -c "$WAN" -p 5201 -t 1 >/dev/null 2>&1 || { echo "Baseline path failed. Is iperf3 -s -p 5201 running on target1?"; exit 1; }
echo "Opening SSH tunnel (enter the bastion password once)"
ssh -p 2222 -M -S "$SOCK" -fN -L "$LPORT:192.168.100.145:5201" "$BASTION_USER@$WAN" || exit 1
SSH_UP=1
echo "Preflight: SSH path"
$IPERF -c 127.0.0.1 -p "$LPORT" -t 1 >/dev/null 2>&1 || { echo "SSH path failed."; exit 1; }

for i in $(seq 1 $TRIALS); do
  run_one baseline "$WAN" 5201 "$i"
  run_one ssh 127.0.0.1 "$LPORT" "$i"
done

ssh -S "$SOCK" -O exit "$BASTION_USER@$WAN" 2>/dev/null
SSH_UP=0

echo "== Phase 2: OpenVPN =="
echo "Connecting VPN"
openvpn3 session-start --config "$OVPN" || { echo "VPN connect failed."; exit 1; }
VPN_UP=1
wait_route present || { echo "The VPN route did not appear."; exit 1; }
sleep 3
echo "Preflight: VPN path"
$IPERF -c "$VPN_TARGET" -p 5201 -t 1 >/dev/null 2>&1 || { echo "VPN path failed. Is iperf3 -s -p 5201 running on target2?"; exit 1; }

for i in $(seq 1 $TRIALS); do
  run_one vpn "$VPN_TARGET" 5201 "$i"
done

echo "Disconnecting VPN"
openvpn3 session-manage --disconnect --config "$OVPN" >/dev/null 2>&1
VPN_UP=0
wait_route absent
echo "Done. Results are in $OUT"
