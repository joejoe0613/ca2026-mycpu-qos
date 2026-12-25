"""Check rising-edge signatures of the pinned reference, including two anomalies."""
import csv
import sys


def require(ok, reason):
    if not ok:
        raise SystemExit(f"FAIL D{case}: {reason}")


with open(sys.argv[1], newline="") as stream:
    rows = list(csv.DictReader(stream))

for case in range(1, 5):
    trace = [r for r in rows if r["case"] == str(case)]
    require(trace and all(r["isolate"] == "0" for r in trace), "missing trace or isolation")
    require(all(int(b["ns"]) - int(a["ns"]) == 10 for a, b in zip(trace, trace[1:])),
            "nonconsecutive samples")
    if case <= 2:
        n = 8 if case == 1 else 36
        for side in ("c", "m"):
            transfers = [r for r in trace if r[side+"v"] == r[side+"r"] == "1"]
            require(len(transfers) == n, "W count")
            for beat, r in enumerate(transfers, 1):
                require(int(r[side+"d"], 16) == 0xca000000 + beat and
                        int(r[side+"l"]) == (beat % 4 == 0), f"{side} beat {beat}")
        require([sum(int(r[k]) for r in trace) for k in ("aw", "db", "ub")]
                == [n//4, n//4, 1], "AW or response counts")
        p = "m" if case == 1 else "c"
        window = [r for r in trace if r[p+"v"] == "1" and int(r[p+"d"], 16) == 0xca000000+n]
        require("".join(r[p+"r"] for r in window) == "0001" and
                int(window[-1]["ns"]) - int(window[0]["ns"]) == 30, "stall coverage")
        flags = "".join(r[p+"l"] for r in window)
        print(f"D{case} {window[0]['ns']}..{window[-1]['ns']} ns WREADY=0001 WLAST={flags}")
        require(flags == ("1111" if case == 1 else "0001"), "unexpected WLAST signature")
    else:
        beats = [r for r in trace if r["ur"] == "1"]
        require(len(beats) == 8 and sum(int(r["ar"]) for r in trace) == 2, "AR/R counts")
        require([int(r["data"], 16) for r in beats] == list(range(0xcb000001, 0xcb000009)),
                "read data")
        require("".join(r["limit"] for r in beats) == ("33333333" if case == 3 else "33331111"),
                "limit schedule")
        require("".join(r["dl"] for r in trace if r["dr"] == "1") == "00010001",
                "downstream RLAST")
        lasts = [i for i, r in enumerate(beats, 1) if r["ul"] == "1"]
        print(f"D{case} {beats[0]['ns']}..{beats[-1]['ns']} ns upstream RLAST beats={lasts}")
        require(lasts == ([8] if case == 3 else []), "unexpected RLAST signature")

print("MATCH 4/4 reference traces (D2 WLAST changed, D4 missing RLAST)")
