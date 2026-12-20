# Task 1 | Reproducibility record

## MyCPU baseline

| Item | Revision |
| --- | --- |
| Repository | [joejoe0613/ca2026-mycpu-qos](https://github.com/joejoe0613/ca2026-mycpu-qos) |
| Branch at measurement | `integrate-t5` |
| `base_commit` (completed T5) | `9905a5533800631d32db256c94b0cffd582edd4c` |
| Upstream MyCPU | `sysprog21/ca2026-mycpu` at `2fa9cfd` |
| Chisel | `7.16.0` (upstream build specification) |

The working tree was clean before the benchmark runs. Use the full base commit above to reproduce B0. Subsequent documentation commits leave this identifier unchanged.

## AXI-RT reference versions

The project specifies the following revisions for the reference harness. The three dependencies follow the AXI-RT release's Bender.lock. B0 runs on the original T5 SoC without the reference harness.

| Component | Tag | Revision |
| --- | --- | --- |
| axi_rt | v0.0.0-alpha.10 | Release tag |
| axi | v0.39.1 | `fccffb5` |
| common_cells | v1.32.0 | `2bd027c` |
| register_interface | v0.4.2 | `d7693be` |

## Tool output

Transcribed from the Linux Mint terminal at the project root.

```text
$ java -version
openjdk version "17.0.21.0.3" 2026-10-24
OpenJDK Runtime Environment (build 17.0.21.0.3+1-24.04.1-Ubuntu)
OpenJDK 64-Bit Server VM (build 17.0.21.0.3+1-24.04.1-Ubuntu, mixed mode, sharing)

$ sbt --version
sbt version in this project: 1.13.1
sbt runner version: 2.0.12

[info] sbt runner (the sbt-the-shell-script) is a runner for any declared version of sbt.
[info] Actual version of the sbt is declared using project/build.properties for each build.

$ verilator --version
Verilator 5.046 2026-02-28 rev v5.046

$ riscv-none-elf-gcc --version
riscv-none-elf-gcc (xPack GNU RISC-V Embedded GCC x86_64) 14.2.0
Copyright (C) 2024 Free Software Foundation, Inc.
This is free software; see the source for copying conditions.  There is NO
warranty; not even for MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
```
