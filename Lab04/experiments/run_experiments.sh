#!/usr/bin/env bash
# Runs every Opty experiment of the report with the headless benchmark.
# Configurations run SEQUENTIALLY (one Erlang VM at a time), because the
# number of transactions is a measured quantity and parallel runs would
# compete for the CPU.
# Results: experiments/results.csv (one line per client and trial).
#
# Usage: experiments/run_experiments.sh [trials] [seconds per trial]
set -euo pipefail

LAB="$(cd "$(dirname "$0")/.." && pwd)"
TRIALS="${1:-3}"
SECS="${2:-3}"
BUILD="$LAB/build"
OUT="$LAB/experiments/results.csv"

# Baseline (few conflicts): 4 clients, 1000 entries, 4 reads, 4 writes, 100 %
C=4; E=1000; R=4; W=4; P=100

JOBLIST=$(mktemp)
job() { echo "$1 $2 $3 $4 $5 $6 $7" >> "$JOBLIST"; }  # cc label C E R W P

for cc in backward; do
  # 3 (i) concurrent clients
  for x in 1 2 4 8 16 32 64 128;  do job $cc clients  $x $E $R $W $P; done
  # 3 (ii) entries in the store
  for x in 10 20 50 100 200 500 1000 5000 10000; do job $cc entries $C $x $R $W $P; done
  # 3 (iii) reads per transaction
  for x in 0 1 2 4 8 16 32 64;    do job $cc reads    $C $E $x $W $P; done
  # 3 (iv) writes per transaction
  for x in 0 1 2 4 8 16 32 64;    do job $cc writes   $C $E $R $x $P; done
  # 3 (v) read/write ratio, 16 operations per transaction
  for x in 0 2 4 6 8 10 12 14 16; do job $cc ratio    $C $E $x $((16 - x)) $P; done
  # 3 (vi) percentage of the store accessed by each client
  for x in 1 2 5 10 25 50 75 100; do job $cc percent  $C $E $R $W $x; done
done

# 5 (a) forward vs backward validation: concurrent clients at the baseline
# and at a higher-contention store of 100 entries
for x in 1 2 4 8 16 32 64 128; do job forward  clients    $x $E  $R $W $P; done
for cc in backward forward; do
  for x in 1 2 4 8 16 32 64 128; do job $cc clients100 $x 100 $R $W $P; done
done

# --------------------------------------------------------------------------
for cc in $(cut -d' ' -f1 "$JOBLIST" | sort -u); do
  mkdir -p "$BUILD/$cc"
  erlc -o "$BUILD/$cc" "$LAB"/src/*.erl "$LAB/experiments/bench.erl"
  if [ "$cc" = forward ]; then erlc -o "$BUILD/$cc" "$LAB"/forward/*.erl; fi
done

echo "cc,label,clients,entries,reads,writes,pct,trial,client,total,ok" > "$OUT"
n=$(wc -l < "$JOBLIST"); i=0
while read -r cc label c e r w p; do
  i=$((i + 1)); echo "[$i/$n] $cc $label C=$c E=$e R=$r W=$w P=$p"
  erl -noshell -pa "$BUILD/$cc" -eval \
    "bench:run(\"$cc\", \"$label\", $c, $e, $r, $w, $p, $SECS, $TRIALS, \"$OUT\"), halt()." \
    > /dev/null
done < "$JOBLIST"
rm -f "$JOBLIST"
echo "results in $OUT ($(($(wc -l < "$OUT") - 1)) rows)"
