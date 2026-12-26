# Deadline-Aware Burst Fragmentation on a Shared AXI4 Memory Port of the MyCPU SoC

**CA2026 Term Project** · [Project specification and development log](https://hackmd.io/@sysprog/HyxTFRGZml) · [Baseline measurements](docs/qos/baseline.md) · [Toolchain and revisions](docs/qos/pins.md)

How much DMA throughput does it cost to let the CPU meet a deadline? This project studies that trade-off by varying how long a DMA transfer can occupy a shared memory port before the arbiter can serve the CPU again.

**Current status** — The AXI-RT reference study is complete. The Python model now selects a fragment size at a single decision point. The next step is to predict throughput and CPU blocking over successive fragments. Shared-port RTL measurements are pending.

## Design under study

The starting point is the [MyCPU T5 SoC](5-soc/). The proposed extension gives the CPU data master and a DMA engine access to a shared AXI4 memory port. A burst splitter creates arbitration opportunities between fragments. A controller will choose the fragment size using the remaining time and byte budget.

For example, a 16-beat read starting at `0x1000` with four bytes per beat transfers 64 bytes. A four-beat limit produces four requests at `0x1000`, `0x1010`, `0x1020` and `0x1030`. The DMA must still receive 16 ordered beats with a single final `RLAST`. Smaller fragments allow more frequent arbitration but may reduce throughput.

The evaluation will compare round-robin arbitration, CPU priority, fixed fragment sizes and adaptive fragmentation. The main measures are CPU request latency, deadline misses and DMA throughput.

## Evidence so far

| Experiment | Observation | Reproduction and data |
| --- | --- | --- |
| T5 baseline without DMA | Adding one RAM wait state increased cycle counts by 45.80% on average across 60 matched runs. Retired instruction counts were unchanged within each pair. | [Method](docs/qos/baseline.md) · [Wait 0](results/qos/b0-bench-w0.csv) · [Wait 1](results/qos/b0-bench-w1.csv) |
| Standalone AXI-RT budget counter | All 14 directed checks passed. With 8 bytes left, a 16-byte charge produced a raw value of 248 and asserted the spent flag. A simultaneous reload took priority over a charge. | [Testbench](reference/axi_rt/tb/tb_rt_counter.sv) · [Simulation log](results/qos/reference/counter.log) |

| AXI-RT reference sweep (Task 1) | Checked 1,024 read and write cases. The 512 modifiable cases produced 1,140 fragments. For non-modifiable requests, the reference rejected some bursts that fit within the limit. | [Behavior and porting decisions](docs/qos/port.md) · [Traces](results/qos/ref/) |
| Experiment grid (Task 2C) | Validated 43 parameter points covering 1,932 **planned** runs. | [Grid](docs/qos/grid.json) · [Validator](scripts/qos/grid.py) |
| Python fragment selector (Task 2D) | An independent checker found zero mismatches across 276,480 regular decisions and 24 directed cases. | [Model](scripts/qos/model.py) · [Checker](scripts/qos/check_select.py) · [Directed cases](results/qos/model/select-directed.csv) |

The baseline quantifies sensitivity to RAM latency. The reference sweep records how the pinned RTL behaves, including corner cases. The selector checks cover the Python decision rule. CPU deadline misses and DMA throughput under contention remain to be measured.

[Waveform gallery](docs/qos/figures/) · [AXI-RT test harness](tools/qos/ref/)

## How the selector works

At each fragment boundary, the model considers 16, 8, 4, 2 and 1 beats in descending order. It chooses the largest size that fits the remaining transfer, byte budget and timing constraint. If none fits, the DMA waits.

For example, with two cycles of setup and one cycle per beat, a four-beat fragment occupies six cycles. With six cycles left before a protected CPU window and no guard time, four beats fit. Reserving two guard cycles reduces the choice to two beats.

## Reproduce the checks

Run each block from the repository root.

### Python model

Use Python 3 to validate the grid, regenerate the decision tables and check them independently.

```sh
python3 scripts/qos/grid.py
python3 scripts/qos/model.py --select
python3 scripts/qos/check_select.py
```

### AXI-RT reference

Use Git, Bash, GNU Make, Python 3, Verilator and a C++ toolchain. The full run regenerates the [reference CSV files](results/qos/ref/).

```sh
git submodule update --init -- tools/qos/ref/
make -C tools/qos/ref check-pins
make -C tools/qos/ref run
python3 scripts/qos/check_ref.py
```

### MyCPU baseline

Follow the [original Lab 3 setup instructions](README-Lab3.md) for the MyCPU toolchain and Chisel Bootcamp prerequisites. See the [T5 guide](5-soc/README.md) for the SoC tests. With the dependencies installed, run the baseline checks from the repository root.

```sh
make -C 5-soc test
make -C 5-soc bench
```

## Attribution

This project builds on [MyCPU](https://github.com/sysprog21/ca2026-mycpu) and uses [PULP AXI-RT v0.0.0-alpha.10](https://github.com/pulp-platform/axi_rt/tree/50153a346b753dc2bc7723c446656a43db35d02d) as the SystemVerilog reference. See the [repository license](LICENSE) and the respective upstream licenses for third-party components.
