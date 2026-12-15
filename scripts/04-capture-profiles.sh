#!/usr/bin/env bash
# Stage 4: pull the CPU profiles out of Parca for the measured runs, and cross-check them
# against Go's own profiler.
#  a) Parca: one merged pprof per run with the agent on (selected by comm label), merged per version.
#  b) Go runtime pprof: a separate 60 s profile per version at the same rate, agent off.
# Output: results/profiles/{parca,go}-{before,after}.pb.gz and *.top.txt, results/profiles/shares.json
# Usage: sudo RATE=200 ./scripts/04-capture-profiles.sh   (after 02-run-matrix.sh, Parca still running)
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=$(pwd)
. scripts/lib.sh
export PATH=/usr/local/go/bin:$PATH
RATE=${RATE:?set RATE}
OUT=results/profiles
mkdir -p "$OUT/runs"

parca_pprof() { # $1 comm, $2 start, $3 end, $4 out file
  curl -fsSG http://127.0.0.1:7070/api/profiles/query \
    --data-urlencode "mode=MODE_MERGE" \
    --data-urlencode "merge.query=parca_agent:samples:count:cpu:nanoseconds:delta{comm=\"$1\"}" \
    --data-urlencode "merge.start=$2" --data-urlencode "merge.end=$3" \
    --data-urlencode "reportType=REPORT_TYPE_PPROF" | jq -er .pprof | base64 -d > "$4"
}

for v in before after; do
  files=()
  for f in results/runs/r*-$v-agent-on.json; do
    id=$(jq -r .id "$f")
    parca_pprof "ingest-$v" "$(jq -r .start "$f")" "$(jq -r .end "$f")" "$OUT/runs/$id.pb.gz"
    files+=("$OUT/runs/$id.pb.gz")
  done
  go tool pprof -proto "${files[@]}" > "$OUT/parca-$v.pb.gz" 2>/dev/null
done

# Go's built-in profiler (SIGPROF, 100 Hz) on the same workload, agent off, as an independent check.
stop_agent
for v in before after; do
  start_service "$v" -E PPROF_ADDR=127.0.0.1:6060
  taskset -c $LOADGEN_CPU vegeta attack -targets=load/targets.txt -rate="$RATE" -duration=75s > /dev/null &
  sleep 10
  curl -fs "http://127.0.0.1:6060/debug/pprof/profile?seconds=60" -o "$OUT/go-$v.pb.gz"
  wait
done
systemctl stop ingest || true

for p in parca-before parca-after go-before go-after; do
  go tool pprof -top -nodecount=25 "$OUT/$p.pb.gz" > "$OUT/$p.top.txt" 2>&1
  go tool pprof -top -cum -nodecount=60 "$OUT/$p.pb.gz" > "$OUT/$p.topcum.txt" 2>&1
done
python3 scripts/profile_shares.py "$OUT" | tee "$OUT/shares.json"
