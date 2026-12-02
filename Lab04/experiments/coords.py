#!/usr/bin/env python3
"""Print pgfplots coordinates from experiments/summary.csv for the report.
Throughput = mean transactions per trial / trial seconds, in thousands/s."""
import csv, sys
from pathlib import Path
SECS = float(sys.argv[1]) if len(sys.argv) > 1 else 3
rows = list(csv.DictReader(open(Path(__file__).resolve().parent / "summary.csv")))
def series(cc, label, x):
    return [r for r in rows if r["cc"] == cc and r["label"] == label], x
spec = [("backward","clients","clients"),("backward","entries","entries"),
        ("backward","reads","reads"),("backward","writes","writes"),
        ("backward","ratio","reads"),("backward","percent","pct"),
        ("forward","clients","clients"),("backward","clients100","clients"),
        ("forward","clients100","clients")]
for cc, label, x in spec:
    rs = [r for r in rows if r["cc"] == cc and r["label"] == label]
    print(f"% {cc} {label}")
    print("thr ", " ".join(f"({r[x]},{float(r['txn'])/SECS/1000:.1f})" for r in rs))
    print("succ", " ".join(f"({r[x]},{r['success']})" for r in rs))
    print("cmin", " ".join(f"({r[x]},{r['client_min']})" for r in rs))
    print("cmax", " ".join(f"({r[x]},{r['client_max']})" for r in rs))
