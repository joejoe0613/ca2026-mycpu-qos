# Deadline-Aware Burst Fragmentation on a Shared AXI4 Memory Port of the MyCPU SoC

**CA2026 Term Project** · [Project specification and development log](https://hackmd.io/@sysprog/HyxTFRGZml) · [Baseline measurements](docs/qos/baseline.md) · [Toolchain and revisions](docs/qos/pins.md)

How much DMA throughput does it cost to let the CPU meet a deadline? This project studies that trade-off by varying how long a DMA transfer can occupy a shared memory port before the arbiter can serve the CPU again.

## Design under study

The starting point is the [MyCPU T5 SoC](5-soc/). The proposed extension gives the CPU data master and a DMA engine access to a shared AXI4 memory port. A burst splitter creates arbitration opportunities between fragments. A controller will choose the fragment size using the remaining time and byte budget.

For example, a 16-beat read starting at `0x1000` with four bytes per beat transfers 64 bytes. A four-beat limit produces four requests at `0x1000`, `0x1010`, `0x1020` and `0x1030`. The DMA must still receive 16 ordered beats with a single final `RLAST`. Smaller fragments allow more frequent arbitration but may reduce throughput.

The evaluation will compare round-robin arbitration, CPU priority, fixed fragment sizes and adaptive fragmentation. The main measures are CPU request latency, deadline misses and DMA throughput.

## Evidence so far

| Experiment | Observation | Reproduction and data |
| --- | --- | --- |
| T5 baseline without DMA | Adding one RAM wait state increased cycle counts by 45.80% on average across 60 matched runs. Retired instruction counts were unchanged within each pair. | [Method](docs/qos/baseline.md) · [Wait 0](results/qos/b0-bench-w0.csv) · [Wait 1](results/qos/b0-bench-w1.csv) |
| Standalone AXI-RT budget counter | All 14 directed checks passed. With 8 bytes left, a 16-byte charge produced a raw value of 248 and asserted the spent flag. A simultaneous reload took priority over a charge. | [Testbench](reference/axi_rt/tb/tb_rt_counter.sv) · [Simulation log](results/qos/reference/counter.log) |

The baseline measures sensitivity to RAM latency. Measuring the effect of fragmentation requires competing CPU and DMA traffic. The counter test injects byte charges directly, so it does not establish which requests the integrated unit accepts.

### Counter waveforms

[Exact exhaustion](docs/qos/figures/counter_normal_exhaustion.png) · [Underflow and recovery](docs/qos/figures/counter_underflow_recovery.png) · [Reload priority](docs/qos/figures/counter_reload_priority.png)

## Verification in progress

The next step is to check the SystemVerilog splitter against expected fragment addresses, lengths and responses. The integrated reference harness will then exercise the splitter, isolation stages and counters together before the Chisel implementation is evaluated.

## Getting started

Follow the [original Lab 3 setup instructions](README-Lab3.md) for the MyCPU toolchain and Chisel Bootcamp prerequisites. See the [T5 guide](5-soc/README.md) for the SoC tests. With the dependencies installed, run the baseline checks from the repository root.

```sh
make -C 5-soc test
make -C 5-soc bench
```

## Attribution

This project builds on [MyCPU](https://github.com/sysprog21/ca2026-mycpu) and uses [PULP AXI-RT v0.0.0-alpha.10](https://github.com/pulp-platform/axi_rt/tree/50153a346b753dc2bc7723c446656a43db35d02d) as the SystemVerilog reference. See the [repository license](LICENSE) and the respective upstream licenses for third-party components.
