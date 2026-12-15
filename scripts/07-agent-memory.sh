#!/usr/bin/env bash
# Stage 7: what the agent's memory number is made of. cgroup memory.current/memory.peak (stage 2)
# include page cache (binaries the agent reads to unwind and upload symbols) and kernel memory
# such as eBPF maps. This samples the breakdown every 10 s for 3 minutes of load on the "after" build.
# Output: results/agent-memory.tsv
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=$(pwd)
. scripts/lib.sh
RATE=${RATE:?set RATE}
OUT=results/agent-memory.tsv
start_parca
stop_agent
start_agent
start_service after
taskset -c $LOADGEN_CPU vegeta attack -targets=load/targets.txt -rate="$RATE" -duration=180s > /dev/null &
echo -e "t_s\tcurrent_mb\tpeak_mb\tanon_mb\tfile_mb\tkernel_mb\tvmrss_mb\tvmhwm_mb" > "$OUT"
pid=$(systemctl show -p MainPID --value parca-agent)
for i in $(seq 0 18); do
  st=$CG/parca-agent.service/memory.stat
  v() { awk -v k="$1" '$1 == k {printf "%.1f", $2/1048576}' "$st"; }
  rss=$(awk '/VmRSS/ {printf "%.1f", $2/1024}' /proc/$pid/status)
  hwm=$(awk '/VmHWM/ {printf "%.1f", $2/1024}' /proc/$pid/status)
  echo -e "$((i*10))\t$(awk '{printf "%.1f", $1/1048576}' $CG/parca-agent.service/memory.current)\t$(awk '{printf "%.1f", $1/1048576}' $CG/parca-agent.service/memory.peak)\t$(v anon)\t$(v file)\t$(v kernel)\t$rss\t$hwm" >> "$OUT"
  sleep 10
done
wait
stop_agent
systemctl stop ingest || true
cat "$OUT"
