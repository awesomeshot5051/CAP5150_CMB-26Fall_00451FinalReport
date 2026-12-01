#!/usr/bin/env python3
import json, socket, statistics as st, sys, time

host, port = sys.argv[1], int(sys.argv[2])
n = int(sys.argv[3]) if len(sys.argv) > 3 else 500
warm = 20
s = socket.create_connection((host, port), timeout=5)
s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
samples = []
for _ in range(n + warm):
    t = time.perf_counter()
    s.sendall(b"x")
    s.recv(1)
    samples.append((time.perf_counter() - t) * 1000)
    time.sleep(0.01)
samples = sorted(samples[warm:])
print(json.dumps({
    "n": len(samples),
    "mean_ms": st.mean(samples),
    "median_ms": st.median(samples),
    "sd_ms": st.stdev(samples),
    "p95_ms": samples[int(0.95 * len(samples)) - 1],
    "p99_ms": samples[int(0.99 * len(samples)) - 1],
    "min_ms": samples[0],
    "max_ms": samples[-1],
}))
