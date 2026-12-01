#!/usr/bin/env python3
# tri-summary.py: summarize tri-bench.sh results (run 1 of each cell discarded as warm-up).
# usage: python3 tri-summary.py results3-DIR [results3-DIR ...]
import glob, json, os, re, statistics as st, sys

cells = {}
for d in sys.argv[1:]:
    for f in sorted(glob.glob(os.path.join(d, "*", "*-run*.json"))):
        cond = os.path.basename(os.path.dirname(f))
        m = re.match(r"(fwd|rev|p4)-run(\d+)\.json", os.path.basename(f))
        if not m:
            continue
        mode, run = m.group(1), int(m.group(2))
        if run == 1:
            continue
        try:
            e = json.load(open(f))["end"]
            recv = e["sum_received"]["bits_per_second"] / 1e6
            retr = e["sum_sent"].get("retransmits", 0)
        except Exception:
            continue
        cells.setdefault((mode, cond), []).append((recv, retr))

order = {"baseline": 0, "ssh": 1, "vpn": 2}
print("| Test | Condition | n | Mean (sd) Mbit/s | Median | Retr. range |")
print("|---|---|---|---|---|---|")
for (mode, cond), v in sorted(cells.items(), key=lambda kv: (kv[0][0], order.get(kv[0][1], 9))):
    bw = [x[0] for x in v]
    sd = st.stdev(bw) if len(bw) > 1 else 0.0
    rt = [x[1] for x in v]
    print(f"| {mode} | {cond} | {len(bw)} | {st.mean(bw):.1f} ({sd:.1f}) | {st.median(bw):.1f} | {min(rt)} to {max(rt)} |")
