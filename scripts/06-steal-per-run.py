#!/usr/bin/env python3
"""Stage 6: attribute hypervisor steal time to each run.

The droplet has shared vCPUs, so the hypervisor sometimes runs other tenants on our cores
("steal"). sar logged per-CPU usage every 10 s during the matrix (started a little after the
first run began). This joins each run window with the sar samples on the service cores (0, 1).
Input: results/sar.bin (sar -P ALL -o results/sar.bin 10 N), results/runs/*.json
Output: results/steal-per-run.json
"""
import datetime as dt, glob, json, os, subprocess, statistics as st

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
raw = subprocess.run(["sadf", "-j", f"{root}/results/sar.bin", "--", "-P", "ALL"], capture_output=True, text=True, check=True).stdout
stats = json.loads(raw)["sysstat"]["hosts"][0]["statistics"]
samples = []
for s in stats:
    ts = s["timestamp"]
    t = dt.datetime.strptime(f'{ts["date"]} {ts["time"]}', "%Y-%m-%d %H:%M:%S").replace(tzinfo=dt.timezone.utc)
    cpus = {c["cpu"]: c for c in s["cpu-load"]}
    samples.append((t, st.mean(cpus[c]["steal"] for c in ("0", "1")), cpus["all"]["steal"]))

def parse(x):
    return dt.datetime.strptime(x, "%Y-%m-%dT%H:%M:%S.%fZ").replace(tzinfo=dt.timezone.utc)

out = {}
for p in sorted(glob.glob(f"{root}/results/runs/*.json")):
    if p.endswith(".vegeta.json"):
        continue
    r = json.load(open(p))
    a, b = parse(r["start"]), parse(r["end"])
    # a sar sample stamped t covers (t-10s, t]; keep samples fully inside the run
    inside = [x for x in samples if a + dt.timedelta(seconds=10) <= x[0] <= b]
    out[r["id"]] = {"samples": len(inside),
                    "steal_pct_service_cores": round(st.mean(x[1] for x in inside), 2) if inside else None,
                    "steal_pct_all": round(st.mean(x[2] for x in inside), 2) if inside else None}
json.dump(out, open(f"{root}/results/steal-per-run.json", "w"), indent=1)
for k, v in out.items():
    print(k, v)
