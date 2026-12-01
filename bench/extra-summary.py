#!/usr/bin/env python3
# usage: python3 -I extra-summary.py results4-udp-DIR results4-lat-DIR
import glob, json, os, re, statistics as st, sys

cells = {}
for d in sys.argv[1:]:
    for f in sorted(glob.glob(os.path.join(d, "*", "*-run*.json"))):
        cond = os.path.basename(os.path.dirname(f))
        m = re.match(r"(udp1g_fwd|udp1g_rev|udp100m_fwd|lat)-run(\d+)\.json", os.path.basename(f))
        if not m or int(m.group(2)) == 1:
            continue
        cell = m.group(1)
        try:
            j = json.load(open(f))
            if cell == "lat":
                v = (j["median_ms"], j["p95_ms"], j["p99_ms"])
            else:
                e = j["end"]
                r = e.get("sum_received")
                if r:
                    x = r
                    rate = r["bits_per_second"] / 1e6
                else:
                    x = e["sum"]
                    rate = x["bits_per_second"] / 1e6 * (1 - x.get("lost_percent", 0) / 100)
                loss = x.get("lost_percent", e["sum"].get("lost_percent", 0))
                jit = x.get("jitter_ms", e["sum"].get("jitter_ms", 0))
                v = (rate, loss, jit)
        except Exception:
            continue
        cells.setdefault((cell, cond), []).append(v)

order = {"baseline": 0, "ssh": 1, "vpn": 2}
keys = sorted(cells, key=lambda k: (k[0], order.get(k[1], 9)))

print("| UDP test | Condition | n | Mean (sd) Mbit/s | Loss % | Jitter ms |")
print("|---|---|---|---|---|---|")
for cell, cond in keys:
    if cell == "lat":
        continue
    v = cells[(cell, cond)]
    bw = [x[0] for x in v]
    sd = st.stdev(bw) if len(bw) > 1 else 0.0
    print(f"| {cell} | {cond} | {len(v)} | {st.mean(bw):.1f} ({sd:.1f}) | {st.mean(x[1] for x in v):.2f} | {st.mean(x[2] for x in v):.3f} |")

print()
print("| Condition | n | Median RTT ms | p95 ms | p99 ms |")
print("|---|---|---|---|---|")
for cell, cond in keys:
    if cell != "lat":
        continue
    v = cells[(cell, cond)]
    print(f"| {cond} | {len(v)} | {st.mean(x[0] for x in v):.3f} | {st.mean(x[1] for x in v):.3f} | {st.mean(x[2] for x in v):.3f} |")
