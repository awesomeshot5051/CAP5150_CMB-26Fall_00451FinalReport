#!/usr/bin/env bash
# pair-bench.sh: alternate unencrypted-baseline and SSH-tunneled iperf3 trials.
# usage: ./pair-bench.sh fwd|rev|p4
set -u
MODE=${1:-fwd}
case "$MODE" in
  fwd) FLAGS="" ;;
  rev) FLAGS="-R" ;;
  p4)  FLAGS="-P 4" ;;
  *) echo "usage: $0 fwd|rev|p4"; exit 1 ;;
esac
WAN=192.168.0.124
BASTION_USER=awesomeshot5051
SOCK=/tmp/bastion-bench.sock
LPORT=15201
TRIALS=6
SSH_OPTS=${SSH_OPTS:-}
OUT=${OUT:-results-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT/baseline" "$OUT/ssh"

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

echo "Preflight: checking the baseline path"
iperf3 -c "$WAN" -p 5201 -t 1 >/dev/null 2>&1 || { echo "Baseline path failed. Is iperf3 -s -p 5201 running on target1?"; exit 1; }

echo "Opening SSH tunnel (enter the bastion password once)"
ssh -p 2222 -M -S "$SOCK" -fN -L "$LPORT:192.168.100.145:5201" $SSH_OPTS "$BASTION_USER@$WAN" || exit 1
trap 'ssh -S "$SOCK" -O exit "$BASTION_USER@$WAN" 2>/dev/null' EXIT

for i in $(seq 1 $TRIALS); do
  f="$OUT/baseline/$MODE-run$i.json"
  iperf3 -c "$WAN" -p 5201 -t 10 $FLAGS -J > "$f" 2>/dev/null
  printf 'baseline run %d: ' "$i"; summary "$f" || echo "FAILED"
  sleep 5
  f="$OUT/ssh/$MODE-run$i.json"
  iperf3 -c 127.0.0.1 -p "$LPORT" -t 10 $FLAGS -J > "$f" 2>/dev/null
  printf 'ssh      run %d: ' "$i"; summary "$f" || echo "FAILED"
  sleep 5
done
echo "Done. Results are in $OUT"
