# continuous-profiling-demo

A small Go event-ingest API with a realistic CPU bug (regular expressions compiled on every call), profiled under steady load with the open-source eBPF profiler [Parca](https://www.parca.dev/) (Parca Agent + Parca server). The repo measures three things at a fixed request rate, with repeated runs:

1. what the fix saves (service CPU cores and latency),
2. what the profiling agent costs (its own CPU and memory, and the service's CPU and p99 with and without it),
3. whether the eBPF profile agrees with Go's built-in profiler.

Companion post: https://devops-daily.com/posts/continuous-profiling-parca-measured

## Run it

On a fresh Ubuntu 24.04 x86_64 box with at least 4 vCPUs (as root, from the repo root):

```bash
python3 scripts/01-gen-load.py            # seeded request bodies (already committed)
./scripts/00-setup.sh                     # pinned Go, Parca, Parca Agent, vegeta; builds both versions; runs the tests
RATE=200 REPS=5 ./scripts/02-run-matrix.sh # 20 measured runs, about 35 minutes
python3 scripts/03-summarize.py           # results/summary.{json,md}
RATE=200 ./scripts/04-capture-profiles.sh # Parca profiles of the runs + Go pprof cross-check
/opt/pw/bin/python scripts/05-screenshots.py   # optional: Parca UI screenshots (needs Playwright)
python3 scripts/06-steal-per-run.py       # optional: hypervisor steal per run (needs sar running during stage 2)
RATE=200 ./scripts/07-agent-memory.sh     # optional: what the agent's memory is made of
```

Nothing listens on a public interface: the service, Parca (7070) and the agent (7071) bind to 127.0.0.1. Use an SSH tunnel to open the Parca UI: `ssh -L 7070:127.0.0.1:7070 root@<box>`.

## What is in here

| Path | What it does |
|---|---|
| `service/` | The API. `rules_before.go` compiles regexes inside `normalizeRoute` and `clientFamily` on every call; `rules_after.go` compiles them once. The build tag `before` picks the slow file. `rules_test.go` checks both builds give identical results on 1,000 seeded events. |
| `scripts/01-gen-load.py` | Seeded (Python `random`, seed 20261218) batches of 25 request-log events, plus the vegeta targets file. vegeta replays the 200 bodies, so after the first pass nearly every event is a duplicate: it still goes through validation, route normalization and client classification, then is dropped before the counters. |
| `scripts/00-setup.sh` | Installs pinned versions with checksum checks, builds `ingest-before` and `ingest-after`, writes `results/environment.txt`. |
| `scripts/lib.sh` | CPU layout: the service gets cores 0-1 (GOMAXPROCS=2), the load generator core 3, the Parca server cores 2-3. The agent is not pinned. |
| `scripts/02-run-matrix.sh` | Per repetition: {before, after} x {agent off, agent on}, order alternated each repetition. 15 s warm-up, 60 s measured. Service and agent CPU come from their cgroup `cpu.stat`, agent memory from `memory.current` and `memory.peak`, latency from vegeta (open-loop, fixed rate). Each run is stamped with a hash of the code, inputs and binaries; the script refuses to mix stamps. |
| `scripts/03-summarize.py` | Means, ranges and paired per-repetition differences. Refuses mixed stamps, mixed rates or any failed request. |
| `scripts/04-capture-profiles.sh` | Pulls one pprof per agent-on run from Parca's API, merges them per version, then takes a 60 s Go `net/http/pprof` profile of each version (agent off) as an independent check. |
| `scripts/profile_shares.py` | Cumulative share of key functions from both profilers. |
| `results/` | Everything the post quotes. |

## Results

One s-4vcpu-8gb DigitalOcean droplet (shared vCPUs, Ubuntu 24.04, kernel 6.8), 200 requests/s, 5 repetitions of 60 s per cell, 240,000 measured requests, 0 failed.

| | service CPU (cores, mean of 5) | p50 | p99 (median of 5) |
|---|---|---|---|
| before, agent off | 0.975 | 4.41 ms | 38.1 ms |
| after, agent off | 0.384 | 1.91 ms | 6.8 ms |

- The fix saved 0.591 cores (60.6%) at the same rate; every one of the 5 paired repetitions saved between 0.528 and 0.653 cores.
- Parca Agent's cgroup used 0.019 cores on average (0.012 to 0.036 over 10 measured minutes, three agent starts) and 128 to 166 MiB of memory (peaks 171 to 346 MiB; the highest was the first start, which made 133 symbol upload attempts).
- On the fixed build we detected no consistent change with the agent on: paired CPU change -0.002 cores (-0.068 to +0.041), p99 change -0.01 ms (-2.2 to +2.9 ms), 5 pairs. On the slow build p99 was higher with the agent in 4 of 5 pairs, but steal time and that build's own p99 swings are too large to tell.
- Parca's samples added up to about 94.5% of the CPU the service's cgroup counted. Its hot-path numbers match Go's own profiler: `regexp.MustCompile` was 0.456 cores in Parca and 0.450 cores in Go pprof.

Details: [`results/summary.md`](results/summary.md), [`results/profiles/shares.json`](results/profiles/shares.json), [`results/steal-per-run.json`](results/steal-per-run.json), [`results/agent-memory.tsv`](results/agent-memory.tsv).

## Gotcha we hit

With the Parca server limited to one CPU (GOMAXPROCS=1), Parca 0.29.1 and 0.30.1 accepted every write from the agent but every query failed with `aggregate field(s) not found []string{"value"}`. Two cores fixed it. See [parca-dev/parca#6209](https://github.com/parca-dev/parca/issues/6209).

## License

MIT
