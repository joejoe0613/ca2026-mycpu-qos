"""Expand the Task 2 design before calibration. Offsets and leads are labels."""
import argparse
import csv
import itertools
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GRID = ROOT / "docs/qos/grid.json"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def points(grid):
    p = grid["primary"]
    axes = grid["core"]
    for h, f, lat in itertools.product(axes["H"], axes["f"], axes["LAT_MAX"]):
        width = int(f * p["P"])
        yield f"h{h}-win{width}-lat{lat}", dict(p, H=h, WIN_LEN=width, LAT_MAX=lat)
    for name, override in grid["slices"].items():
        yield name, {**p, **override}


def expand(grid):
    for name, point in points(grid):
        pct = point["budget_pct"]
        budget = None if pct is None else point["P"] * grid["workload"]["beat_bytes"] * pct // 100
        configs = grid["configs"] + (grid["finite_only"] if pct is not None else [])
        offsets = grid["offsets"]
        for template in configs:
            variants = [template]
            if template.endswith("-b"):
                variants = [template[:-1] + str(b) for b in grid["sizes"]]
            deltas = grid["v2s"]["lead_delta_cycles"] if template == "v2s" else [None]
            for config, delta, offset in itertools.product(
                    variants, deltas, offsets["fixed_cycles"] + [offsets["fourth"]]):
                yield dict(point, point=name, config=config, offset_slot=offset,
                           lead_delta=delta, budget_r=budget, budget_w=budget,
                           cpu_run_max=grid["CPU_RUN_MAX"])


def validate(g):
    check(g["primary"] == dict(H=2, w=0, P=4096, WIN_START=0, WIN_LEN=2048,
                               LAT_MAX=6, G=0, GAP=0, budget_pct=None, bg="wfi"), "primary")
    check(g["core"] == dict(H=[0, 1, 2, 4], f=[.25, .5, .75], LAT_MAX=[6, 10, 18]), "axes")
    check(g["sizes"] == [1, 2, 4, 8, 16], "fragment sizes")
    check(g["configs"] == ["v0", "v1", "v2-b", "v2s", "v3"] and
          g["finite_only"] == ["v2q-b"], "config families")
    check(g["v2s"]["lead_delta_cycles"] == [-8, 0, 8], "timer leads")
    check(g["offsets"]["fixed_cycles"] == [0, 1025, 2055] and
          g["offsets"]["fourth"] == "v1_boundary", "offset slots")
    check(g["CPU_RUN_MAX"] == 8 and g["deadline_factor"] == 1.5, "policy")
    expected = [{"w": 1}, {"G": 2}, {"budget_pct": 75}, {"budget_pct": 50},
                {"bg": "loop"}, {"GAP": 16}, {"GAP": 64}]
    overrides = list(g["slices"].values())
    check(len(overrides) == 7 and all(x in overrides for x in expected), "slices")
    pts = list(points(g))
    check(len(dict(pts)) == len({tuple(sorted(p.items())) for _, p in pts}) == 43, "points")
    for name, p in pts:
        check(p["P"] - p["WIN_LEN"] >= p["H"] + 1 + p["w"] + p["G"], name)
    rows = list(expand(g))
    keys = {(r["point"], r["config"], r["offset_slot"], r["lead_delta"]) for r in rows}
    check(len(keys) == len(rows) == 1932, "run keys")
    check({r["budget_r"] for r in rows} == {None, 8192, 12288}, "quota bytes")
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--csv", type=Path, help="optional uncalibrated preview")
    args = parser.parse_args()
    rows = validate(json.loads(GRID.read_text()))
    if args.csv:
        args.csv.parent.mkdir(parents=True, exist_ok=True)
        with args.csv.open("w", newline="") as stream:
            out = csv.DictWriter(stream, fieldnames=list(rows[0]), lineterminator="\n")
            out.writeheader()
            out.writerows(rows)
    print("PASS 36 core + 7 slices = 43 points, 1932 unique planned runs")
    print("Task 3 inputs pending: V1 boundary offset, streaming L_isr and CPU profile")
