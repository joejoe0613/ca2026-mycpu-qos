"""Task 2E-1. DMA-only timing for aligned, repeating 64 KiB copies.

Model intervals are half-open. Count R and W payload handshakes individually,
including simultaneous RLAST and first W. All responses are successful.
No CPU, finite budget, ISR or measured calibration is assumed here.
"""
import csv
import json
from typing import NamedTuple

from model import ROOT, SIZES, select_fragment, service_time


class Fragment(NamedTuple):
    start: int
    end: int
    direction: str
    offset: int  # beats within the current copy
    beats: int

    def payload(self, h, w):
        if self.direction == "R":
            return range(self.start + h + 1 + w, self.end + 1, 1 + w)
        return (self.start, *range(self.start + h + 1, self.start + h + self.beats))


def stream(stop, h, w, fixed=None, window=None, gap=0, start=0, words=16384):
    """Yield fragments. fixed=None selects V3. Window starts at phase zero."""
    if min(h, w, gap) < 0 or words <= 0 or (fixed is not None and fixed not in SIZES):
        raise ValueError("invalid DMA settings")
    if window is not None:
        period, length, limit, guard = window
        if not 0 < length <= period or min(limit, guard) < 0:
            raise ValueError("invalid window")
    t = start
    while t < stop:
        for base in range(0, words, 16):
            size = min(16, words - base)
            for direction in ("R", "W"):
                remaining = size
                while remaining:
                    if t >= stop:
                        return
                    if fixed is not None:
                        b = min(fixed, remaining)
                    else:
                        # With windows disabled there is no slack constraint.
                        slack, lat, g = 0, service_time(16, h, w), 0
                        if window is not None:
                            phase = t % period
                            slack = 0 if phase < length else period - phase
                            lat, g = limit, guard
                        b = select_fragment(slack, 16, remaining, h, w, lat, g)
                        if not b:
                            t += 1
                            continue
                    end = t + service_time(b, h, w)
                    yield Fragment(t, end, direction, base + size - remaining, b)
                    remaining -= b
                    t = end
                t += gap  # once per original burst, including R to W


def measure(cycles, h, w, fixed, window=None):
    # Pre-roll for one complete measurement interval before counting [0,C).
    r = wr = 0
    for frag in stream(cycles, h, w, fixed, window, start=-cycles):
        if frag.end < 0:
            continue
        count = sum(0 <= t < cycles for t in frag.payload(h, w))
        if frag.direction == "R":
            r += count
        else:
            wr += count
    return r, wr


def run(folder):
    grid = json.loads((ROOT / "docs/qos/grid.json").read_text())
    nc = grid["negative_control"]
    p = grid["primary"]
    if (nc["windows"], nc["budget_pct"], nc["GAP"], nc["w"], nc["copy_bytes"],
            nc["repeat"], grid["sizes"]) != (False, None, 0, 0, 65536, True, list(SIZES)):
        raise ValueError("unsupported negative control")
    if (p["WIN_START"], p["GAP"], p["budget_pct"]) != (0, 0, None):
        raise ValueError("unsupported primary settings")
    c = nc["cycles"]
    if c <= 0 or c % 32 or c % p["P"]:
        raise ValueError("expected whole R/W pairs at H=0 and whole periods")
    rows = []
    window = (p["P"], p["WIN_LEN"], p["LAT_MAX"], p["G"])
    for case, hs, w, win in (("saturated", nc["H"], 0, None),
                             ("primary_dma_only", [p["H"]], p["w"], window)):
        for h in hs:
            for fixed in (*SIZES, None):
                name = "v3" if fixed is None else f"v2-{fixed}"
                r, wr = measure(c, h, w, fixed, win)
                total = r + wr
                ideal = ""
                if win is None:
                    b = fixed or 16
                    cost = service_time(b, h, w)
                    ideal = f"{c*b/cost:.6f}"
                    if (h == 0 and total != c) or abs(total*cost-c*b) > 2*b*cost:
                        raise ValueError(f"negative control failed for {name}, H={h}")
                rows.append((case, name, h, w, c, r, wr, total, f"{total/c:.9f}", ideal))
    folder.mkdir(parents=True, exist_ok=True)
    with (folder / "dma-only.csv").open("w", newline="") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow("case config H w C R W beats thr saturated_formula_beats".split())
        writer.writerows(rows)
    print(f"PASS DMA-only model, {len(rows)} rows in {folder / 'dma-only.csv'}")
