#!/usr/bin/env python3
"""Summarise experiments/results.csv (one line per client and trial).

Output (experiments/summary.csv), one line per configuration:
  cc, label, clients, entries, reads, writes, pct, trials,
  txn        mean number of transactions (all clients) per trial
  txn_std    standard deviation of txn over the trials
  success    committed / total over all trials and clients (%)
  client_min, client_max
             lowest / highest success rate of a single client in any trial (%)
  client_std mean over trials of the std. deviation between clients (pp)
"""
import csv
import statistics as st
import sys
from collections import OrderedDict
from pathlib import Path

here = Path(__file__).resolve().parent
src = Path(sys.argv[1]) if len(sys.argv) > 1 else here / "results.csv"
dst = here / "summary.csv"

KEY = ["cc", "label", "clients", "entries", "reads", "writes", "pct"]
groups = OrderedDict()
with open(src) as f:
    for row in csv.DictReader(f):
        trials = groups.setdefault(tuple(row[k] for k in KEY), OrderedDict())
        trials.setdefault(row["trial"], []).append(
            (int(row["total"]), int(row["ok"])))

with open(dst, "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(KEY + ["trials", "txn", "txn_std", "success",
                      "client_min", "client_max", "client_std"])
    for key, trials in groups.items():
        txn = [sum(t for t, _ in cl) for cl in trials.values()]
        ok = sum(o for cl in trials.values() for _, o in cl)
        rates = [[100 * o / t for t, o in cl if t > 0] for cl in trials.values()]
        flat = [r for tr in rates for r in tr]
        w.writerow(list(key) + [
            len(trials),
            round(st.mean(txn)),
            round(st.stdev(txn)) if len(txn) > 1 else 0,
            f"{100 * ok / sum(txn):.2f}",
            f"{min(flat):.2f}", f"{max(flat):.2f}",
            f"{st.mean(st.pstdev(tr) for tr in rates):.2f}",
        ])
print(f"wrote {dst}")
