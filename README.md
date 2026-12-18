# Memory-Aware Systolic Array: SRAM Bank-Mapping and Capacity-Aware GEMM Tiling

This project studies how on-chip memory organisation affects a systolic-array GEMM accelerator under a 64 KiB SRAM budget. It has two parts, and their numbers are reported separately on purpose:

1. **RTL track (SystemVerilog).** An 8-bank SRAM with per-bank request FIFOs and four bank-mapping policies. It feeds a stall-aware systolic array, and memory-service cycles, latency and FIFO occupancy are measured in simulation.
2. **Analytical track (Python).** Models that choose GEMM tile sizes that fit in 64 KiB, then estimate operand traffic and bank-service cycles for 11 workloads.

| | |
|---|---|
| **Context** | B.Tech project, Electronics Engineering (VLSI Design & Technology), VIT Chennai |
| **Completed** | October–November 2026 |
| **Team** | Team project, 3 students |
| **Contribution** | Joint team effort: all three members worked together across the design, verification and analysis. |
| **Tools** | SystemVerilog, Icarus Verilog, GTKWave/VCD, Python 3 |

## Source code

The full source (RTL, testbenches, Python models, CSV results) is in the team's shared repository: **[systolic-memory-research](https://github.com/sanINFj/systolic-memory-research)**.

This repository is the project write-up: architecture, results, an independent re-run of the RTL benchmark, and the plots.

## Architecture

```mermaid
flowchart LR
    subgraph Requests
      A[Operand A reads] --> M
      B[Operand B reads] --> M
    end
    M[bank_mapper<br/>P0 modulo / P1 split A-B /<br/>P2 operand-aware / P3 XOR] --> F
    F[8 x bank_fifo<br/>depth 32, tagged requests] --> S[8 x 8 KiB SRAM banks<br/>= 64 KiB]
    S -->|tagged responses| G[response gating]
    G --> SA[systolic_array_stall<br/>stall-aware PEs]
    SA --> C[C = A x B]
```

| Parameter (from RTL) | Value |
|---|---|
| Banks × bank size | 8 × 8192 B = 64 KiB |
| Per-bank request FIFO depth | 32 |
| Requests enqueued per cycle | up to 16 |
| Address width / tag width | 13 bits / 8 bits |
| Data types | INT8 operands, INT32 accumulators |

### Bank-mapping policies (`bank_mapper.sv`)

| Policy | Rule |
|---|---|
| P0 Modulo | Contiguous global byte layout (A at `row·K+idx`, B at `32768+row·N+idx`); `bank = addr[2:0]` |
| P1 Split A/B | A: `bank = row mod 4` (banks 0–3); B: `bank = 4 + (col mod 4)` (banks 4–7) |
| P2 Operand-aware | A banked by row: `bank = row mod 8`; B banked by column: `bank = (col + 4) mod 8`, with the B region starting at local address 4096 |
| P3 XOR | `bank = row[2:0] XOR index[2:0]`, with compact collision-free local indexing per bank |

### Capacity-aware tiling model

For a tile BM × BK × BN, the resident footprint is

`footprint = BM·BK + BK·BN + 4·BM·BN` bytes (INT8 A and B tiles, plus an INT32 C accumulator).

Tiles larger than 65,536 B are rejected. Among the tiles that fit, the selector minimises modelled total traffic, then operand-tile loads. Ties go to the larger footprint.

## Verification

| Test | Result |
|---|---|
| Stall-aware 2×2 systolic GEMM, A=[[1,2],[3,4]], B=[[5,6],[7,8]] | C=[[19,22],[43,50]], all 4 outputs match |
| Response-gated streaming 2×2 GEMM from banked SRAM | 8/8 responses, 4/4 outputs match, 23 cycles (16 operand-wait) |
| Memory-fed 8×8 GEMM | 128 requests / 128 responses, all outputs verified |
| End-to-end banked SRAM → 8×8 array | 64/64 outputs match the reference |
| Concurrent memory benchmark, 4 policies × 3 shapes | All responses and tags verified, zero FIFO overflow |
| Physical-mapping Python unit tests | 5/5 pass |

### Independent re-run (December 2026)

While preparing this portfolio, the public source was re-run with **Icarus Verilog 13.0** and Python 3.9:

- **Testbenches.** 11 of 14 SystemVerilog testbenches compile, run and print PASS. The other three:
  - `banked_sram_tb` needs a `sim/` output directory to exist. This is an environment issue, not a design failure.
  - `memory_fed_stall_gemm_debug_tb` is a debug variant and reports 3 output mismatches. The non-debug `memory_fed_stall_gemm_tb` passes.
  - `pe_tb` has stale port names that no longer match `pe.sv`.
- **Benchmark sweep.** All 12 policy × shape runs reproduce the report's cycle, latency and overflow figures exactly ([`results/reproduced_rtl_policy_sweep.csv`](results/reproduced_rtl_policy_sweep.csv)), using [`scripts/reproduce_policy_sweep.sh`](scripts/reproduce_policy_sweep.sh). That script was written for this check in Dec 2026; it is not part of the original project.
- **Tile selector.** `model/capacity_tile_selector.py` regenerates `capacity_tile_results.csv` with identical values.
- **Yosys 0.72.**
  - `bank_mapper` synthesises with no inferred latches (1,123 generic cells).
  - `bank_fifo` synthesises to 26,915 generic cells. The 32-deep FIFOs are built from flip-flops, which is why the count is so large.
  - `banked_sram.sv` and `systolic_array_stall.sv` use unpacked-array port syntax (`logic [2:0] x [N]`) that the Yosys built-in parser rejects. They simulate correctly in Icarus. Synthesising them would need sv2v or a commercial front end.

## Results

### RTL memory-service benchmark (measured in simulation)

![RTL service cycles](assets/results/rtl_service_cycles.svg)

| Shape (requests) | Policy | Total cycles | Avg / max latency | Max FIFO occupancy | Overflow |
|---|---|---:|---:|---:|---:|
| 8×8×8 (128) | P0 modulo | 17 | 5.00 / 9 | 9 | 0 |
| | P1 split A/B | 21 | 7.25 / 14 | 14 | 0 |
| | P2 operand-aware | 20 | 6.50 / 12 | 12 | 0 |
| | P3 XOR | 17 | 5.00 / 9 | 9 | 0 |
| 10×8×10 (160) | P0 / P3 | 21 | 6.00 / 11 | 11 | 0 |
| | P1 / P2 | 30 / 27 | 9.10 / 20, 7.80 / 17 | 20 / 17 | 0 |
| 13×7×11 (168) | P0 / P3 | 23 | 6.26 / 12 | 12 | 0 |
| | P1 / P2 | 29 / 30 | 8.95 / 23, 7.57 / 19 | 23 / 19 | 0 |

**Finding.** For these request orders, modulo and XOR tie for the fewest service cycles. Split A/B puts each operand on only half the banks, which raises queue depth and latency. This ranking applies only to these request sequences.

### Capacity-aware tiling (analytical model)

![Traffic reduction](assets/results/tile_traffic_reduction.svg)

The selected tiles fit within 64 KiB for all 11 workloads. Compared with a fixed 8×8×8 tiling, estimated operand traffic falls by between 34.22 % (edge_13x29x17) and 87.88 % (rectangular_1). For square_256, the tile chosen was 64×128×128, using 57,344 B (87.5 % of capacity), for an 85.29 % reduction.

### Full-GEMM banking model (analytical)

In this model, split A/B and operand-aware mapping reach the ideal service-cycle count for the main workloads. Modulo adds conflict stalls: for example, 69,120 vs 67,072 cycles for square_128, and 1,406 vs 314 cycles for edge_13x29x17, where the maximum bank load falls from 12 to 2.

**Why the RTL and analytical rankings differ.** The two tracks use different request schedules and measure different things. They are reported as separate evidence, not merged into one policy ranking.

## Limitations

- **Memory service only.** The RTL cycle count covers request issue plus response drain, not total GEMM runtime.
- **No overlap.** The memory-fed GEMM tests are staged and response-gated; memory access and compute are not fully overlapped.
- **Few traces.** Only three short request traces were benchmarked in RTL.
- **Models, not measurements.** Analytical traffic and service cycles are model outputs. The model assumes no inter-tile reuse and a single write of C.
- **No physical data.** No synthesis to a standard-cell library, no timing, area, power or SRAM macro.
- **Tied policies.** Split and operand-aware mapping give identical results in the analytical dataset, so this data does not separate them.

## Future work

- Fully overlapped memory and compute pipeline, reporting end-to-end GEMM cycles for all four policies.
- Randomised request orderings, with latency distributions.
- Cross-check the analytical service model against RTL traces.
- Standard-cell synthesis for area and timing of the mapping logic and FIFOs.

## Team

Team project by three students, School of Electronics Engineering, VIT Chennai. Joint team effort: all three members worked together across the design, verification and analysis.

## References

H. T. Kung, "Why Systolic Architectures?", *Computer*, 1982 · Y.-H. Chen et al., "Eyeriss", *IEEE JSSC*, 2017 · A. Samajdar et al., "SCALE-Sim", arXiv:1811.02883 · A. Parashar et al., "Timeloop", ISPASS 2019 (listed as MICRO in the original report; verify) · H. Kwon et al., "MAESTRO", MICRO 2019 · F. Han et al., *IEICE Electronics Express*, 2017.
