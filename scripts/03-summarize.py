#!/usr/bin/env python3
"""Stage 3: summarize results/runs/*.json into results/summary.json and results/summary.md.

Refuses to mix runs from different code (the stamp), and refuses runs with failed requests.
"""
import glob, json, os, statistics as st, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
runs = [json.load(open(p)) for p in sorted(glob.glob(f"{root}/results/runs/*.json")) if not p.endswith(".vegeta.json")]
if not runs:
    sys.exit("no runs")
stamps = {r["stamp"] for r in runs}
if len(stamps) != 1:
    sys.exit(f"mixed stamps: {stamps}")
rates = {r["rate"] for r in runs}
if len(rates) != 1:
    sys.exit(f"mixed rates: {rates}")
bad = [r["id"] for r in runs if r["success"] < 1.0]
if bad:
    sys.exit(f"runs with failed requests: {bad}")

def stats(xs):
    return {"n": len(xs), "mean": st.mean(xs), "min": min(xs), "max": max(xs),
            "stdev": st.stdev(xs) if len(xs) > 1 else 0.0}

cells = {}
for v in ("before", "after"):
    for a in ("off", "on"):
        rs = [r for r in runs if r["version"] == v and r["agent"] == a]
        c = {
            "service_cores": stats([r["service_cores"] for r in rs]),
            "p50_ms": stats([r["latency_ms"]["p50"] for r in rs]),
            "p99_ms": stats([r["latency_ms"]["p99"] for r in rs]),
            "achieved_rate": stats([r["achieved_rate"] for r in rs]),
            "requests": sum(r["requests"] for r in rs),
            "service_mem_mb": stats([r["service_mem_bytes"] / 2**20 for r in rs]),
        }
        if a == "on":
            c["agent_cores"] = stats([r["agent_cores"] for r in rs])
            c["agent_mem_current_mb"] = stats([r["agent_mem_current_bytes"] / 2**20 for r in rs])
            c["agent_mem_peak_mb"] = stats([r["agent_mem_peak_bytes"] / 2**20 for r in rs])
        cells[f"{v}/agent-{a}"] = c

def paired(metric, a_key, b_key):
    """Per-repetition difference b - a, so slow drift over the session cancels out."""
    out = []
    for rep in sorted({r["rep"] for r in runs}):
        ra = [r for r in runs if r["rep"] == rep and f'{r["version"]}/agent-{r["agent"]}' == a_key]
        rb = [r for r in runs if r["rep"] == rep and f'{r["version"]}/agent-{r["agent"]}' == b_key]
        if ra and rb:
            out.append(metric(rb[0]) - metric(ra[0]))
    return stats(out)

cores = lambda r: r["service_cores"]
p99 = lambda r: r["latency_ms"]["p99"]
p50 = lambda r: r["latency_ms"]["p50"]
summary = {
    "stamp": stamps.pop(), "rate_rps": rates.pop(), "runs": len(runs),
    "cells": cells,
    "fix_saving_cores_agent_off": paired(cores, "before/agent-off", "after/agent-off"),
    "fix_saving_cores_agent_on": paired(cores, "before/agent-on", "after/agent-on"),
    "fix_saving_pct_agent_off": 100 * (1 - cells["after/agent-off"]["service_cores"]["mean"] / cells["before/agent-off"]["service_cores"]["mean"]),
    "fix_p99_change_ms_agent_off": paired(p99, "before/agent-off", "after/agent-off"),
    "agent_service_cores_delta_before": paired(cores, "before/agent-off", "before/agent-on"),
    "agent_service_cores_delta_after": paired(cores, "after/agent-off", "after/agent-on"),
    "agent_p99_delta_ms_before": paired(p99, "before/agent-off", "before/agent-on"),
    "agent_p99_delta_ms_after": paired(p99, "after/agent-off", "after/agent-on"),
    "agent_p50_delta_ms_before": paired(p50, "before/agent-off", "before/agent-on"),
    "agent_p50_delta_ms_after": paired(p50, "after/agent-off", "after/agent-on"),
}
json.dump(summary, open(f"{root}/results/summary.json", "w"), indent=2)

f = lambda s, d=3: f'{s["mean"]:.{d}f} (min {s["min"]:.{d}f}, max {s["max"]:.{d}f}, n={s["n"]})'
lines = [f"# Summary ({summary['runs']} runs, {summary['rate_rps']} req/s, stamp {summary['stamp']})", "",
         "| cell | service cores | p50 ms | p99 ms | agent cores | agent mem peak MB |", "|---|---|---|---|---|---|"]
for k, c in cells.items():
    lines.append(f"| {k} | {f(c['service_cores'])} | {f(c['p50_ms'], 2)} | {f(c['p99_ms'], 2)} | "
                 f"{f(c['agent_cores']) if 'agent_cores' in c else '-'} | {f(c['agent_mem_peak_mb'], 0) if 'agent_mem_peak_mb' in c else '-'} |")
lines += ["", "Paired per-repetition differences (second minus first):", ""]
for k, v in summary.items():
    if isinstance(v, dict) and "mean" in v:
        lines.append(f"- {k}: {f(v, 3)}")
lines.append(f"- fix_saving_pct_agent_off: {summary['fix_saving_pct_agent_off']:.1f}%")
open(f"{root}/results/summary.md", "w").write("\n".join(lines) + "\n")
print("\n".join(lines))
