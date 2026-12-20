# B0 | How sensitive is MyCPU to RAM latency?

## 2026-12-20 | Development log

I measured the original T5 SoC before adding DMA traffic. Increasing `RAM_WAIT` from 0 to 1 increased measured cycles in all 60 matched cases. The mean increase was **45.80%**. The size of the penalty varied with the pipeline, ISA and workload.

## Method

I used the [pinned T5 build](pins.md) and ran the same ten workloads for each pipeline and ISA pair. The suite contains Dhrystone, DureMark and eight QR code cases covering table and bitwise implementations at levels L, M, Q and H.

The preliminary checks passed for all four targets. The SoC suite ran 116 tests, the program checks covered 25 programs, co-simulation compared 17 programs against the golden model, and ACT4 passed 101 tests across 10 suites.

To reproduce the measurements, start at the repository root with the T5 prerequisites installed. Save each CSV before the next run overwrites the build output. These commands use a temporary directory to preserve the original results.

```bash
(
  set -e
  out=$(mktemp -d)
  echo "$out"
  cd 5-soc
  make test
  make test-programs
  make cosim-programs
  make act4
  make bench
  cp ../build/bench/t5.csv "$out/b0-bench-w0.csv"
  make bench RAM_WAIT=1
  cp ../build/bench/t5.csv "$out/b0-bench-w1.csv"
)
```

## Results

I paired [W0](../../results/qos/b0-bench-w0.csv) and [W1](../../results/qos/b0-bench-w1.csv) by pipeline, architecture and benchmark after removing the W1 variant suffix `+w1`. Each file had 60 unique cases. All 120 rows had `exit = 0`. Each pair had identical `instret` in the measured region.

For each pair I computed `100 * (cycles_w1 / cycles_w0 - 1)` using the program's measured `cycles` field. The `run_cycles` field covers the whole execution and can repeat across QR code cases. Each row below averages ten individual percentage changes with equal weight.

| Pipeline | Architecture | Cases | Mean cycle increase |
| --- | --- | ---: | ---: |
| Stall | rv32i_zicsr | 10 | 37.70% |
| Stall | rv32im_zicsr | 10 | 26.23% |
| Forward | rv32i_zicsr | 10 | 61.00% |
| Forward | rv32im_zicsr | 10 | 50.38% |
| EarlyBranch | rv32i_zicsr | 10 | 54.59% |
| EarlyBranch | rv32im_zicsr | 10 | 44.91% |

For example, Stall on RV32I took 592,545 cycles for Dhrystone at W0 and 774,058 at W1. Both runs retired 244,520 instructions. CPI rose from 2.423 to 3.166.

The smallest increase was 24.35% for Stall on RV32IM with `qrcode-table-H`. The largest was 64.40% for Forward on RV32I with `qrcode-bitwise-Q`.

## Interpretation and next experiment

Forward had the largest relative penalty on both ISAs. A larger percentage can result from a lower W0 cycle count, so the percentage alone cannot rank absolute performance. Eight of the ten workloads are QR code cases, which gives that family substantial weight in the overall mean.

B0 measures sensitivity to the RAM wait setting. It provides no estimate of the speedup achievable through arbitration. I will retain both CSVs for regression checks, verify the AXI-RT reference harness, and later compare CPU cycles with and without competing DMA traffic at a fixed RAM wait setting.
