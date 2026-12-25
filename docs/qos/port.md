# AXI-RT reference behavior for the Chisel port

## Experiment

Run these commands from the repository root with Git, Bash, GNU Make, Python 3,
Verilator and a C++ toolchain. The Level 4 sweep does not need Bender.

```bash
git submodule update --init -- tools/qos/ref/
make -C tools/qos/ref run
python3 scripts/qos/check_ref.py
```

The full run repeats the smoke, budget and corner tests and then checks the
sweep before publishing four CSVs in [results/qos/ref](../../results/qos/ref/).
The separate target `make -C tools/qos/ref sweep` only generates the two
sweep traces under `build/qos/ref/sweep/`. It does not update recorded results.

The [driver](../../tools/qos/ref/sweep_cases.svh) sends one INCR burst after
each reset to the pinned AXI-RT unit (commit `50153a3`). It uses ID 1, address
`0x1000`, four bytes per beat, full write strobes and a 240-byte budget.
Each run holds the limit constant. The slave accepts downstream addresses
and write beats independently. It returns read data in order at one beat per
cycle when available and sends one OKAY B per completed write fragment.
A locally rejected transfer has no memory-side address handshake.

## Measured support for non-modifiable requests

The sweep covers reads and writes with AxCACHE 2 and 0, encoded AxLEN 0–15
and encoded limit 0–15. The 512 modifiable cases yielded 1,140 fragments.
For an original burst of N = len + 1 beats and a cap C = len_limit + 1,
the checker requires ceil(N/C) fragments starting at 4096 + 4*i*C bytes
for zero-based index i, with at most C beats in each. It checks one final
upstream RLAST or B for the original burst.

The other 512 cases yielded 900 downstream fragments. Read and write agreed
in all 256 non-modifiable cells. The matrix below summarizes the measured
[support.csv](../../results/qos/ref/support.csv). Rows give len and columns
give len_limit. Both axes use hex digits. S means split, P means passed whole
and E means local SLVERR.

| len / limit | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | A | B | C | D | E | F |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | P | E | E | E | E | E | E | E | E | E | E | E | E | E | E | E |
| 1 | S | P | E | E | E | E | E | E | E | E | E | E | E | E | E | E |
| 2 | S | S | P | E | E | E | E | E | E | E | E | E | E | E | E | E |
| 3 | S | S | S | P | E | E | E | E | E | E | E | E | E | E | E | E |
| 4 | S | S | S | S | P | E | E | E | E | E | E | E | E | E | E | E |
| 5 | S | S | S | S | S | P | E | E | E | E | E | E | E | E | E | E |
| 6 | S | S | S | S | S | S | P | E | E | E | E | E | E | E | E | E |
| 7 | S | S | S | S | S | S | S | P | E | E | E | E | E | E | E | E |
| 8 | S | S | S | S | S | S | S | S | P | E | E | E | E | E | E | E |
| 9 | S | S | S | S | S | S | S | S | S | P | E | E | E | E | E | E |
| A | S | S | S | S | S | S | S | S | S | S | P | E | E | E | E | E |
| B | S | S | S | S | S | S | S | S | S | S | S | P | E | E | E | E |
| C | S | S | S | S | S | S | S | S | S | S | S | S | P | E | E | E |
| D | S | S | S | S | S | S | S | S | S | S | S | S | S | P | E | E |
| E | S | S | S | S | S | S | S | S | S | S | S | S | S | S | P | E |
| F | S | S | S | S | S | S | S | S | S | S | S | S | S | S | S | P |

The [txn_supported implementation](../../tools/qos/ref/axi_rt/src/axi_gran_burst_splitter.sv#L101-L126)
returns early when len >= len_limit. Its comment restricts splitting of
non-modifiable INCR bursts to lengths above 16 beats. For this grid:

- **S, 120 cells**. Every len > len_limit is split despite the restriction.
  At limit 3 the unit splits a 16-beat read into four four-beat reads.
- **P, 16 cells**. Every len = len_limit passes whole.
- **E, 120 cells**. Every len < len_limit is rejected even though it fits.
  At limit 3 a two-beat read returns SLVERR on both beats. This is a separate
  support limitation. The comment on splitting alone does not specify which
  requests a slave must accept.

These results describe the reference. The planned CPU path bypasses
fragmentation and the DMA marks bursts modifiable. The Chisel comparison
must distinguish reference behavior from the intended port policy.

## Reading the traces

In [split.csv](../../results/qos/ref/split.csv), dir is R or W and all other
fields are decimal. Group by txn. Each accepted fragment has a zero-based
frag_index, byte address and AXI-encoded frag_len (beats minus one). Its
inclusive start_cycle and end_cycle mark downstream AR to final R or AW to B.
Rejected transactions use one row with frag_index, addr and frag_len all -1
and upstream request/completion cycles. The 2,280 data rows thus contain
2,040 fragments and 240 rejection records. Upstream fields repeat per
transaction. upstream_resp uses 0 for OKAY and 2 for SLVERR.
upstream_last_count counts accepted RLASTs for reads and B responses for
writes. Sample at rising edges. These cycles are testbench timings, not CPU
latency measurements.

The [budget trace](../../results/qos/ref/budget.csv) records pre-update state
with period_i = 63. B3 and B4 each accept an uncharged handshake. In the
[corner trace](../../results/qos/ref/integrated.csv), D2 changes the internal
WLAST on acceptance after three stalled cycles and D4 receives eight beats
with zero accepted upstream RLASTs after a live limit change. Matching these
observations does not establish protocol compliance. For the port, check
WLAST stability during stalls and keep the active limit fixed while earlier
responses are outstanding.
