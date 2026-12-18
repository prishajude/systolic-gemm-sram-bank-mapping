#!/usr/bin/env bash
# Re-runs the concurrent memory-service benchmark for all 4 bank-mapping
# policies x 3 request shapes using Icarus Verilog.
#
# Provenance: written in Dec 2026 while preparing this portfolio, to
# reproduce Table 4.1/4.2 of the project report. It is NOT part of the
# original project code. Run it from the root of a checkout of the
# source repository (see README, "Source code").
set -euo pipefail
TB=concurrent_policy_perf_tb
OUT=${1:-reproduced_rtl_policy_sweep.csv}
: > "$OUT"
for shape in "8 8 8" "10 8 10" "13 7 11"; do
  set -- $shape
  for p in 0 1 2 3; do
    iverilog -g2012 -P$TB.BANK_POLICY=$p -P$TB.M=$1 -P$TB.K=$2 -P$TB.N=$3 \
      -o /tmp/$TB.vvp rtl/*.sv tb/$TB.sv
    vvp -n /tmp/$TB.vvp | grep '^PERF_SUMMARY' >> "$OUT"
  done
done
cat "$OUT"
