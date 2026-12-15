#!/usr/bin/env python3
"""Read the `go tool pprof -top -cum` outputs and report the cumulative share of a few functions.

Usage: profile_shares.py results/profiles
"""
import json, re, sys

FUNCS = ["main.normalizeRoute", "main.clientFamily", "regexp.MustCompile", "regexp.compile",
         "main.validEmail", "main.eventID", "encoding/json.(*Decoder).Decode", "runtime.mallocgc", "runtime.gcBgMarkWorker"]
out = {}
d = sys.argv[1]
for p in ["parca-before", "parca-after", "go-before", "go-after"]:
    txt = open(f"{d}/{p}.topcum.txt").read()
    m = re.search(r"of ([0-9.]+)(\w*) total", txt)
    total = f"{m.group(1)}{m.group(2)}" if m else None
    shares = {}
    for f in FUNCS:
        for line in txt.splitlines():
            cols = line.split()
            name = " ".join(cols[5:])
            for suffix in (" (inline)", " (partial-inline)"):
                name = name.removesuffix(suffix)
            if len(cols) >= 6 and name == f:
                shares[f] = float(cols[4].rstrip("%"))
                break
        else:
            shares[f] = None  # not in the top 60 nodes of this profile
    out[p] = {"total": total, "cum_pct": shares}
print(json.dumps(out, indent=2))
