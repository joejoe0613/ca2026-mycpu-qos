"""Independent CSV check using an arithmetic cap and highest set bit."""
import argparse
import csv
from collections import Counter
from itertools import product, zip_longest
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "results/qos/model"
HEADER = "S,Q_remaining,N_remaining,H,w,LAT_MAX,G,B".split(",")


def expected(s, q, n, h, w, lat, guard):
    cycles = lat if s == 0 else s - guard
    cap = min(16, q, n, (cycles - h) // (1 + w))
    return 0 if cap < 1 else 1 << (cap.bit_length() - 1)


def check(path, keys):
    counts = Counter()
    with path.open(newline="") as stream:
        rows = csv.reader(stream)
        if next(rows, None) != HEADER:
            raise ValueError(f"{path}: wrong header")
        for i, (key, row) in enumerate(zip_longest(keys, rows), 2):
            if key is None or row is None or len(row) != 8:
                raise ValueError(f"{path}:{i} missing, extra or malformed row")
            values = tuple(map(int, row))
            if values[:-1] != key:
                raise ValueError(f"{path}:{i} expected {key}, got {values[:-1]}")
            b = expected(*key)
            if values[-1] != b:
                raise ValueError(f"{path}:{i} {key} expected B={b}, got {values[-1]}")
            counts[b] += 1
    print(f"PASS {path.name}: {sum(counts.values())} rows, zero mismatches")
    return counts


def verify(folder):
    q = [0, 1, 2, 3, 4, 7, 8, 15, 16]
    keys = product(range(64), q, q[1:], [0, 1, 2, 4, 15], range(2), [6, 10, 18], [0, 2])
    counts = check(folder / "select.csv", keys)
    if sum(counts.values()) != 276480:
        raise ValueError("regular coverage")
    print("B histogram:", dict(sorted(counts.items())))
    top = 1073741823
    edges = [(s, quota, 16, 15, 1, 6, 2)
             for s in [64, 4095, 65535] for quota in [0, 15, 16, 3072, 65536, top]]
    edges.extend([(48, top, 16, 15, 1, 6, 2), (49, top, 16, 15, 1, 6, 2),
                  (0, top, 16, 15, 1, 6, 2), (0, top, 16, 15, 1, 18, 2),
                  (64, top, 7, 2, 0, 6, 0), (65535, top, 1, 15, 1, 6, 2)])
    check(folder / "select-directed.csv", edges)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=OUT)
    try:
        verify(parser.parse_args().out)
    except (OSError, ValueError, csv.Error) as exc:
        parser.exit(1, f"FAIL {exc}\n")
