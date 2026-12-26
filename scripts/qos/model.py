"""Task 2D: V3 selector at a new fragment boundary. All sizes are beats."""
import argparse
import csv
import json
import tempfile
from itertools import product
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "results/qos/model"
SIZES = (1, 2, 4, 8, 16)
HEADER = ("S", "Q_remaining", "N_remaining", "H", "w", "LAT_MAX", "G", "B")
MAX_PERIOD = 1 << 16
# Stress assumption for Task 5: 32-bit remaining byte count, 4 bytes per beat.
MAX_QUOTA = ((1 << 32) - 1) // 4


def service_time(b, h, w):
    return h + b * (1 + w)


def select_fragment(s, q, n, h, w, lat_max, g):
    """S=0 inside a window. Return 0 (wait) when nothing fits."""
    if min(s, q, n, h, w, lat_max, g) < 0:
        raise ValueError("selector inputs must be nonnegative")
    for b in reversed(SIZES):
        if b > q or b > n:
            continue
        t = service_time(b, h, w)
        if (t <= lat_max if s == 0 else t + g <= s):
            return b
    return 0


def regular():
    counts = (1, 2, 3, 4, 7, 8, 15, 16)
    return product(range(64), (0,) + counts, counts, (0, 1, 2, 4, 15),
                   (0, 1), (6, 10, 18), (0, 2))


def directed(grid):
    p = grid["primary"]["P"]
    # 3072 beats is the largest finite quota in the frozen experiment.
    pct = max(v.get("budget_pct", 0) for v in grid["slices"].values())
    quota = p * pct // 100
    for slack in (64, p - 1, MAX_PERIOD - 1):
        for q in (0, 15, 16, quota, MAX_PERIOD, MAX_QUOTA):
            yield slack, q, 16, 15, 1, 6, 2
    # Probe carry/truncation at the largest H and w in the selection sweep.
    # For B=16, T=47 and T+G=49. Check both sides of equality.
    for slack in (48, 49):
        yield slack, MAX_QUOTA, 16, 15, 1, 6, 2
    yield 0, MAX_QUOTA, 16, 15, 1, 6, 2
    yield 0, MAX_QUOTA, 16, 15, 1, 18, 2
    yield 64, MAX_QUOTA, 7, 2, 0, 6, 0
    yield MAX_PERIOD - 1, MAX_QUOTA, 1, 15, 1, 6, 2


def generate(folder):
    grid = json.loads((ROOT / "docs/qos/grid.json").read_text())
    if tuple(grid["sizes"]) != SIZES or grid["workload"]["beat_bytes"] != 4:
        raise ValueError("unexpected grid size or beat width")
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=folder) as stage:
        staged = []
        for name, inputs, count in (("select.csv", regular(), 276480),
                                    ("select-directed.csv", directed(grid), 24)):
            path = Path(stage) / name
            with path.open("w", newline="") as stream:
                writer = csv.writer(stream, lineterminator="\n")
                writer.writerow(HEADER)
                rows = 0
                for key in inputs:
                    writer.writerow((*key, select_fragment(*key)))
                    rows += 1
            if rows != count:
                raise ValueError(f"{name}: {rows} rows, expected {count}")
            staged.append(path)
        for path in staged:
            path.replace(folder / path.name)
    print(f"Wrote 276480 regular and 24 directed decisions to {folder}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--select", action="store_true")
    mode.add_argument("--dma-only", action="store_true")
    mode.add_argument("--contention", action="store_true")
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args()
    if args.select:
        generate(args.out)
    elif args.contention:
        from contention import run
        run(ROOT / "build/qos/contention" if args.out == OUT else args.out)
    else:
        from dma_model import run
        run(args.out)
