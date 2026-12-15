#!/usr/bin/env bash
# Stage 2: the measured runs. For each repetition, run {before, after} x {agent off, agent on}
# at the same fixed request rate, alternating the order so drift does not favor one cell.
# Output: results/runs/<run-id>.json (one file per run) and results/runs/<run-id>.bin (raw vegeta results).
# Usage: sudo RATE=400 REPS=5 ./scripts/02-run-matrix.sh
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=$(pwd)
. scripts/lib.sh
RATE=${RATE:?set RATE, requests per second}
REPS=${REPS:-5}
WARMUP=${WARMUP:-15s}
DURATION=${DURATION:-60s}
OUT=results/runs
mkdir -p "$OUT"
exec 9>"$OUT/.lock"; flock -n 9 || { echo "another run is writing $OUT" >&2; exit 1; }
STAMP=$(code_stamp)
if ls "$OUT"/*.json >/dev/null 2>&1 && ! grep -q "\"stamp\": \"$STAMP\"" "$OUT"/*.json; then
  echo "results/runs holds runs from other code; move them away first" >&2; exit 1
fi
start_parca

one_run() { # $1 version, $2 agent(on|off), $3 rep
  local v=$1 agent=$2 rep=$3 id="r${3}-${1}-agent-${2}"
  start_service "$v"
  taskset -c $LOADGEN_CPU vegeta attack -targets=load/targets.txt -rate="$RATE" -duration="$WARMUP" > /dev/null
  local t0 w0 s0 a0=0 s1 a1=0 t1 w1
  t0=$(date -u +%FT%T.%3NZ); w0=$(date +%s.%N); s0=$(usage_usec ingest)
  [ "$agent" = on ] && a0=$(usage_usec parca-agent)
  taskset -c $LOADGEN_CPU vegeta attack -targets=load/targets.txt -rate="$RATE" -duration="$DURATION" > "$OUT/$id.bin"
  s1=$(usage_usec ingest); w1=$(date +%s.%N); t1=$(date -u +%FT%T.%3NZ)
  local amem=null apeak=null
  if [ "$agent" = on ]; then a1=$(usage_usec parca-agent); amem=$(mem_current parca-agent); apeak=$(mem_peak parca-agent); fi
  local smem; smem=$(mem_current ingest)
  vegeta report -type=json < "$OUT/$id.bin" > "$OUT/$id.vegeta.json"
  jq -n --arg id "$id" --arg v "$v" --arg agent "$agent" --argjson rep "$rep" --argjson rate "$RATE" \
     --arg start "$t0" --arg end "$t1" --arg stamp "$STAMP" \
     --argjson w0 "$w0" --argjson w1 "$w1" --argjson s0 "$s0" --argjson s1 "$s1" --argjson a0 "$a0" --argjson a1 "$a1" \
     --argjson amem "$amem" --argjson apeak "$apeak" --argjson smem "$smem" \
     --arg loadavg "$(cut -d' ' -f1-3 /proc/loadavg)" \
     --slurpfile vg "$OUT/$id.vegeta.json" '
    ($vg[0]) as $r |
    ($w1 - $w0) as $wall_s |
    {id: $id, version: $v, agent: $agent, rep: $rep, rate: $rate, start: $start, end: $end, stamp: $stamp,
     wall_s: $wall_s,
     service_cpu_s: (($s1 - $s0) / 1e6),
     service_cores: (($s1 - $s0) / 1e6 / $wall_s),
     agent_cpu_s: (if $agent == "on" then ($a1 - $a0) / 1e6 else null end),
     agent_cores: (if $agent == "on" then ($a1 - $a0) / 1e6 / $wall_s else null end),
     agent_mem_current_bytes: $amem, agent_mem_peak_bytes: $apeak, service_mem_bytes: $smem,
     loadavg: $loadavg,
     requests: $r.requests, achieved_rate: $r.rate, success: $r.success,
     status_codes: $r.status_codes, errors: $r.errors,
     duration_s: ($r.duration / 1e9),
     latency_ms: {p50: ($r.latencies["50th"] / 1e6), p90: ($r.latencies["90th"] / 1e6),
                  p95: ($r.latencies["95th"] / 1e6), p99: ($r.latencies["99th"] / 1e6),
                  max: ($r.latencies.max / 1e6), mean: ($r.latencies.mean / 1e6)}}' > "$OUT/$id.json"
  jq -c '{id, cores: (.service_cores * 1000 | round / 1000), p99: .latency_ms.p99, success, agent_cores}' "$OUT/$id.json"
}

for rep in $(seq 1 "$REPS"); do
  if [ $((rep % 2)) -eq 1 ]; then agents="off on"; versions="before after"; else agents="on off"; versions="after before"; fi
  for agent in $agents; do
    if [ "$agent" = on ]; then start_agent; else stop_agent; fi
    for v in $versions; do one_run "$v" "$agent" "$rep"; done
  done
done
stop_agent
systemctl stop ingest || true
echo "done: $(ls "$OUT"/*.json | wc -l) runs in $OUT"
