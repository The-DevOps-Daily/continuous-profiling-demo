# Shared helpers for the stage scripts. Source it, do not run it.
CG=/sys/fs/cgroup/system.slice
SERVICE_CPUS="0 1"     # the service gets two cores
LOADGEN_CPU=3          # vegeta runs on its own core
PARCA_CPUS="2 3"       # the Parca server (a separate machine in real life). Give it at least two cores:
                       # with GOMAXPROCS=1, Parca 0.29/0.30 queries fail with "aggregate field(s) not found"
                       # (parca-dev/parca#6209). The load generator shares core 3; the server is mostly idle.
# The agent is NOT pinned: like in production, it runs wherever the scheduler puts it.

usage_usec() { awk '/^usage_usec/ {print $2}' "$CG/$1.service/cpu.stat"; }
mem_current() { cat "$CG/$1.service/memory.current"; }
mem_peak() { cat "$CG/$1.service/memory.peak" 2>/dev/null || echo null; }

start_parca() {
  systemctl is-active -q parca && return
  mkdir -p /var/lib/parca/data
  systemd-run -q --unit=parca -p CPUAffinity="$PARCA_CPUS" -p WorkingDirectory=/var/lib/parca \
    /usr/local/bin/parca --config-path="$REPO/config/parca.yaml" --http-address=127.0.0.1:7070 --log-level=warn
  for i in $(seq 1 60); do curl -fs -o /dev/null http://127.0.0.1:7070/ && return; sleep 1; done
  echo "parca server did not start" >&2; exit 1
}

start_agent() {
  systemctl is-active -q parca-agent && return
  systemd-run -q --unit=parca-agent \
    /usr/local/bin/parca-agent --node=lab --http-address=127.0.0.1:7071 \
      --remote-store-address=127.0.0.1:7070 --remote-store-insecure --analytics-opt-out
  for i in $(seq 1 60); do curl -fs -o /dev/null http://127.0.0.1:7071/ && break; sleep 1; done
  sleep 20   # let it load the eBPF programs and finish its start-up work
}

stop_agent() { systemctl stop parca-agent 2>/dev/null || true; systemctl reset-failed parca-agent 2>/dev/null || true; }

start_service() { # $1 = before|after, extra env as $2...
  local v=$1; shift
  systemctl stop ingest 2>/dev/null || true; systemctl reset-failed ingest 2>/dev/null || true
  : > /var/log/ingest/ingest.log
  systemd-run -q --unit=ingest -p CPUAffinity="$SERVICE_CPUS" -E GOMAXPROCS=2 "$@" /opt/ingest/ingest-$v
  for i in $(seq 1 50); do curl -fs -o /dev/null http://127.0.0.1:8080/healthz && return; sleep 0.2; done
  echo "service did not start" >&2; exit 1
}

code_stamp() {
  (cd "$REPO" && cat service/*.go config/parca.yaml load/targets.txt scripts/lib.sh scripts/02-run-matrix.sh /opt/ingest/ingest-before /opt/ingest/ingest-after | sha256sum | cut -c1-16)
}
