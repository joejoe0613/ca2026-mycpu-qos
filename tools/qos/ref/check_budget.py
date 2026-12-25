"""Check the pre-edge budget trace and the state on each following edge."""
import csv
import sys
from itertools import groupby

def require(ok, msg):
    if not ok:
        raise SystemExit("FAIL " + msg)

def check(name, rows, initial, expected):
    events = []
    prev = None
    count = 0
    for i, row in enumerate(rows):
        r = {k: int(v) for k, v in row.items() if k != "txn"}
        here = f"{name} cycle {r['cycle']}"
        raw, period = r["budget_left_raw"], r["period_left"]
        a, n = r["accepted"], r["charge_bytes"]
        spent, iso, reload = r["spent"], r["isolate"], r["reload"]
        charged = r["charged"]
        require(0 <= raw <= 255 and 0 <= period <= 63, here+" range")
        require(reload == (period == 0) and spent == iso, here+" flags")
        require(charged == (a and not spent and not reload), here+" charge enable")
        require(n == (4 if name=="B4" else 16) * a, here+" byte count")
        if prev is None:
            require(raw == initial and not spent and period==63, here+" initial state")
        else:
            require((r["cycle"],raw,period,spent)==prev, here+" state transition")
        if a:
            events.append((raw,charged,reload,iso))
            if name=="B4" and len(events)==2:
                require(i>0 and rows[i-1]["isolate"]=="0", here+" first isolation edge")
        if reload:
            count += 1
        new = initial if reload else raw - n*charged
        prev = (r["cycle"]+1,new%256,63 if reload else period-1,
                0 if reload else int(spent or new<=0))
    require(events==expected, f"{name} handshakes {events}")
    require(count==1 and raw==initial and not spent, name+" recovery")
    print(f"PASS {name} accepted={len(events)} charged={sum(e[1] for e in events)} reloads={count}")

spec = {
    "B1": (32, [(32,1,0,0),(16,1,0,0)]),
    "B2": (24, [(24,1,0,0),(8,1,0,0)]),
    "B3": (64, [(64,1,0,0),(48,0,1,0)]),
    "B4": (4,  [(4,1,0,0),(0,0,0,1)]),
}
with open(sys.argv[1],newline="") as src:
    groups = [(k,list(g)) for k,g in groupby(csv.DictReader(src),lambda r:r["txn"])]
require([k for k,_ in groups]==list(spec), "case order or coverage")
for k, rows in groups:
    check(k,rows,*spec[k])
print("PASS 4/4 budget trace checks")
