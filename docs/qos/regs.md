# DMA and QoS register interface

Task 3A design proposal, before RTL. The project fixes the 4 KiB region at
`0x1000_2000`, the descriptor units and the window rules. The offsets, bit
assignments and software sequencing below are local design choices. Check them
against `software/runtime/include/qos.h` in `QosRegsSpec` when implemented.

## Access rules

The new slave is present in V0 and V1 and later QoS builds. B0 keeps the T5 map.
Offsets are bytes from the base. Registers are aligned 32-bit little-endian
words. RW denotes read/write, RO read-only, W1C write one to clear and W1P
a command pulse that reads as zero. Honor WSTRB on every write. Reserved bits
read as zero and ignore writes. Unmapped words and unaligned addresses return
SLVERR. Hardware setting a sticky flag wins over clearing it in the same cycle.

## DMA engine

| Offset | Register | Access | Reset | Fields |
|---|---|---|---|---|
| 0x000 | CTRL | Mixed | 0 | Start [0] W1P, stop [1] W1P, repeat [2] RW, irq [3] RW |
| 0x004 | STATUS | Mixed | 0 | Busy [0] RO, done [1] W1C, err [2] W1C |
| 0x008 | SRC | RW | 0 | Source byte address [31:0] |
| 0x00C | DST | RW | 0 | Destination byte address [31:0] |
| 0x010 | ROWS | RW | 0 | Row count [31:0] |
| 0x014 | COLS | RW | 0 | Words per row [31:0] |
| 0x018 | SRC_STRIDE | RW | 0 | Bytes between source row starts [31:0] |
| 0x01C | DST_STRIDE | RW | 0 | Bytes between destination row starts [31:0] |
| 0x020 | GAP | RW | 0 | Idle cycles between original bursts [31:0] |

1. Clear old done and err flags by writing 0x6 to STATUS. Program the descriptor.
2. Write start together with the desired repeat and irq bits. Snapshot the
   descriptor at start. Stop wins over start. Starting while busy sets err
   and leaves the current descriptor intact.
3. Validate before issuing any address. Require nonzero dimensions, aligned
   addresses and strides, disjoint source and destination regions and all
   accessed words in RAM. Use widened arithmetic for row ends. Reject a bad
   descriptor with err and no DMA traffic. Compare actual row ranges if their
   bounding spans intersect.
4. Split each row at 16 words and at both source and destination 4 KiB
   boundaries. A stop finishes the current burst and prevents the next one.
   Only a completed copy sets done. Repeat restarts the same descriptor.
   Completion interrupt level is irq AND done. Keep irq clear in measured runs.

## Port control

| Offset | Register | Access | Reset | Fields |
|---|---|---|---|---|
| 0x100 | QOS_CTRL | Mixed | 0 | Window enable [0] RW, apply [1] W1P, read quota enable [2] RW, write quota enable [3] RW |
| 0x104 | QOS_STATUS | Mixed | 0 | Active window enable [0] RO, err [1] W1C, pending [2] RO |
| 0x108 | WIN_PERIOD | RW | 4096 | Period in cycles [16:0], including 65536 |
| 0x10C | WIN_START | RW | 0 | First protected phase [15:0] |
| 0x110 | WIN_LEN | RW | 2048 | Protected cycles [16:0] |
| 0x114 | LAT_MAX | RW | 6 | DMA service limit in cycles [31:0] |
| 0x118 | GUARD | RW | 0 | Guard cycles [31:0] |
| 0x11C | BUDGET_R | RW | 0 | Read bytes per period [31:0] |
| 0x120 | BUDGET_W | RW | 0 | Write bytes per period [31:0] |
| 0x124 | LEN_LIMIT | RW | 15 | Maximum beats minus one [3:0] |

Write shadow settings first, then issue apply with the enable bits. Validate
the complete tuple on apply. P must be a power of two from 256 to 65536,
start < P, start + length <= P and P - length >= H + 1 + w + guard.
Check with widened sums. Invalid settings set err, cancel pending updates
and disable window control. A valid snapshot takes effect at the next
strictly future phase zero of the requested period on mtime. The most recent
valid apply replaces an earlier pending snapshot. Readback returns shadow
values. Poll pending before starting a timed run.

A disabled quota means unlimited. An enabled zero quota means no credit.
V0 and V1 use whole bursts and ignore quota and length controls. Keep
LEN_LIMIT writable for ISR calibration. In V2s its write takes effect at the
next original burst independently of period apply. V3 chooses at each fragment.
H and w are elaboration parameters. MARK snapshots use the simulation harness.
