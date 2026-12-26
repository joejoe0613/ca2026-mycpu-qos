# Task 3A integration plan

Source review of MyCPU T5 at 65cf87c. This document describes proposed wiring.
See the [register interface](regs.md) before implementing the new slave.

## Where to split the path

In [Soc.scala](../../5-soc/src/main/scala/mycpu/soc/Soc.scala), the I and D
masters feed the existing Lite crossbar. Region 6 uses perMaster = true.
Preserve that region and append the QoS slave at index 7 only in non-base builds.
Use the existing slave helper to map region indices to physical ports.

```mermaid
flowchart TD
    I["CPU instruction"] --> X["AXI4-Lite crossbar"]
    D["CPU data"] --> X
    X -->|RAM I| R["QosRam"]
    X -->|RAM D| A["Axi4LiteToAxi4"]
    X -->|MMIO| G["QosRegs"]
    G -. descriptor .-> M["DmaEngine"]
    M -->|whole bursts in V0 and V1| P["QosPort"]
    A --> P
    P -->|AXI4 data| R
```

- Keep the original Axi4LiteRam branch for base. Preserve the instruction
  response timing, load port priority and byte masks in QosRam. Both ports
  must see one coherent RAM image. Retain the CPU bus probe before arbitration.
- Translate CPU data to LEN=0, SIZE=2, INCR, CACHE=0. Preserve the address
  and strobes. Handle independent AW and W arrivals without adding a cycle
  when both are ready. Do not route MMIO through the shared RAM arbiter.
- Reserve the DMA connection for Task 4 FragSeq. Use a pass-through in V0/V1.
  V0 uses round-robin. V1 gives CPU priority with the outside-window
  eight-grant limit. Hold ownership through the response. Permit a new
  handshake in the cycle of the prior RLAST or B transfer.
- Extend the existing MEIP OR with enabled DMA completion. Sample the
  same CLINT time for window and grant decisions. Keep SimCtrl MARK intact.

## Bring-up sequence and acceptance criteria

1. Implement Axi4, Axi4Checker, QosRam and the Lite adapter. Check all
   read/write boundary pairs, response timing, unsupported requests and
   partial stores. A rejected transaction must leave memory intact.
2. Add QosPort, DMA and registers. Test row tails, both 4 KiB limits,
   copy contents, canaries, backpressure, interrupt clearing and fairness.
3. Wire SocConfig, Emit, Makefile, build.sbt and the test configuration.
   Include the new Scala source directories and separate build targets by
   QOS, TXN_OVERHEAD and QOS_LOG. Reject random RAM waits outside base.
4. Add MARK counter snapshots in sim/main.cpp, the parser and benchmark
   checker. Build qos-directed, qos-periodic and qos-gemm with a host oracle.
5. With V1, DMA idle, H=0, SYNC_READ=1 and QOS_LOG=0, preserve each bench
   CSV before the next run. Compare cycles, instret and every hpm field
   against B0 for 60 unique keys at each of w=0 and w=1. Run test,
   test-programs, cosim-programs and act4. Check V0/V1 programs and copies.
6. Record CPU response-to-request gaps and idle job durations, the V1
   address handshake at E-1 and idle/streaming ISR latency. Retain trace
   evidence. Use these inputs to resume Task 2 before committing V3 RTL.
