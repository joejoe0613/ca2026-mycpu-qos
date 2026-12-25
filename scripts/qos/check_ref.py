"""Validate measured AXI-RT reference traces independently of the SV driver."""
import argparse
import csv
import subprocess
import sys
from collections import Counter
from itertools import groupby, product
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REF = ROOT / "tools/qos/ref"
SPLIT = ("dir,cache,len,len_limit,txn,frag_index,addr,frag_len,start_cycle,"
         "end_cycle,upstream_beats,upstream_resp,upstream_last_count")
SUPPORT = "len,len_limit,cache,split,slverr"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_table(path, header):
    with path.open(newline="") as stream:
        reader = csv.reader(stream)
        require(next(reader, None) == header.split(","), f"{path}: header")
        for i, row in enumerate(reader, 2):
            require(len(row) == len(header.split(",")), f"{path}:{i}: width")
            try:
                yield tuple(v if k == "dir" else int(v)
                            for k, v in zip(header.split(","), row))
            except ValueError as exc:
                raise ValueError(f"{path}:{i}: {exc}") from exc


def check_split(folder):
    grid = set(product("RW", (0, 2), range(16), range(16)))
    seen, ids, measured = set(), set(), {}
    fragments = Counter()
    previous = -1
    rows = read_table(folder / "split.csv", SPLIT)
    for txn, group in groupby(rows, key=lambda r: r[4]):
        entries = list(group)
        key = entries[0][:4]
        direction, cache, length, limit = key
        label = f"txn {txn} {key}"
        require(key in grid and key not in seen, label + " duplicate or out of range")
        require(txn > 0 and txn not in ids, label + " reused ID")
        seen.add(key)
        ids.add(txn)
        n, cap = length + 1, limit + 1
        rejected = cache == 0 and length < limit
        expected = 0 if rejected else (n + cap - 1) // cap
        require(len(entries) == max(expected, 1), label + " row count")
        last_end = -1
        for i, row in enumerate(entries):
            require(row[:4] == key, label + " mixed transaction")
            index, address, flen, start, end, beats, resp, lasts = row[5:]
            require((beats, resp, lasts) == (n, 2 if rejected else 0, 1),
                    label + " beats, response or completion")
            want = (-1, -1, -1) if rejected else (
                i, 0x1000 + 4*i*cap, min(cap, n-i*cap) - 1)
            require((index, address, flen) == want, label + f" fragment {i}")
            require(previous < start <= end and last_end < end, label + " timing")
            previous, last_end = start, end
        previous = last_end
        fragments[cache] += sum(r[5] >= 0 for r in entries)
        if cache == 0:
            flags = (int(len(entries) > 1), int(entries[0][11] == 2))
            cell = (length, limit, cache)
            require(measured.setdefault(cell, flags) == flags, label + " R/W mismatch")
    require(seen == grid, f"missing cases: {len(grid-seen)}, first {sorted(grid-seen)[:3]}")
    support = {}
    for l, m, c, split, error in read_table(folder / "support.csv", SUPPORT):
        cell = (l, m, c)
        require(cell not in support and measured.get(cell) == (split, error),
                f"support mismatch or duplicate {cell}")
        support[cell] = (split, error)
    require(support == measured, "support coverage")
    counts = Counter(support.values())
    print(f"PASS 4A 512 modifiable cases, {fragments[2]} fragments")
    print(f"MATCH 4B 512 non-modifiable cases, {fragments[0]} fragments")
    print(f"support: {counts[1,0]} split, {counts[0,0]} whole, {counts[0,1]} SLVERR (R/W agree)")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", nargs="?", type=Path, default=ROOT / "results/qos/ref")
    args = parser.parse_args()
    check_split(args.folder)
    for suite in ("budget", "integrated"):
        subprocess.run([sys.executable, str(REF / f"check_{suite}.py"),
                        str(args.folder / f"{suite}.csv")], check=True)
    print("Level 4 verified: 1024 transactions, 256 support cells, budget and corner traces")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, csv.Error, subprocess.CalledProcessError) as exc:
        sys.exit(f"FAIL {exc}")
