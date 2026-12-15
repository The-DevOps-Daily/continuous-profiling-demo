#!/usr/bin/env bash
# Stage 0: install pinned tools on a fresh Ubuntu 24.04 x86_64 box and build both service versions.
# Run as root from the repo root: sudo ./scripts/00-setup.sh
set -euo pipefail
GO_VERSION=1.27.5
GO_SHA256=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
PARCA_VERSION=0.30.1
AGENT_VERSION=0.52.1
VEGETA_VERSION=12.13.0
cd "$(dirname "$0")/.."
REPO=$(pwd)
DL=$(mktemp -d)

apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq jq python3 curl ca-certificates sysstat >/dev/null

# Go
curl -fsSL -o "$DL/go.tgz" "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz"
echo "${GO_SHA256}  $DL/go.tgz" | sha256sum -c -
rm -rf /usr/local/go && tar -C /usr/local -xzf "$DL/go.tgz"
export PATH=/usr/local/go/bin:$PATH

# Parca server
curl -fsSL -o "$DL/parca.tgz" "https://github.com/parca-dev/parca/releases/download/v${PARCA_VERSION}/parca_${PARCA_VERSION}_Linux_x86_64.tar.gz"
curl -fsSL -o "$DL/parca-checksums.txt" "https://github.com/parca-dev/parca/releases/download/v${PARCA_VERSION}/checksums.txt"
(cd "$DL" && grep " parca_${PARCA_VERSION}_Linux_x86_64.tar.gz$" parca-checksums.txt | sed "s| parca_.*| parca.tgz|" | sha256sum -c -)
tar -C "$DL" -xzf "$DL/parca.tgz" parca && install -m 755 "$DL/parca" /usr/local/bin/parca

# Parca Agent
curl -fsSL -o "$DL/parca-agent" "https://github.com/parca-dev/parca-agent/releases/download/v${AGENT_VERSION}/parca-agent_${AGENT_VERSION}_Linux_x86_64"
curl -fsSL -o "$DL/agent-checksums.txt" "https://github.com/parca-dev/parca-agent/releases/download/v${AGENT_VERSION}/checksums.txt"
(cd "$DL" && grep " parca-agent_${AGENT_VERSION}_Linux_x86_64$" agent-checksums.txt | sed "s| parca-agent_.*| parca-agent|" | sha256sum -c -)
install -m 755 "$DL/parca-agent" /usr/local/bin/parca-agent

# vegeta (load generator)
curl -fsSL -o "$DL/vegeta.tgz" "https://github.com/tsenart/vegeta/releases/download/v${VEGETA_VERSION}/vegeta_${VEGETA_VERSION}_linux_amd64.tar.gz"
curl -fsSL -o "$DL/vegeta-checksums.txt" "https://github.com/tsenart/vegeta/releases/download/v${VEGETA_VERSION}/vegeta_${VEGETA_VERSION}_checksums.txt"
(cd "$DL" && grep " vegeta_${VEGETA_VERSION}_linux_amd64.tar.gz$" vegeta-checksums.txt | sed "s| vegeta_.*| vegeta.tgz|" | sha256sum -c -)
tar -C "$DL" -xzf "$DL/vegeta.tgz" vegeta && install -m 755 "$DL/vegeta" /usr/local/bin/vegeta

# Build both versions of the service. Same source, the build tag swaps the rules file.
mkdir -p /opt/ingest /var/log/ingest
(cd service && go test -tags before ./... && go test ./...)
(cd service && go build -tags before -o /opt/ingest/ingest-before . && go build -o /opt/ingest/ingest-after .)

mkdir -p results
{
  echo "kernel=$(uname -r)"
  echo "os=$(. /etc/os-release; echo "$PRETTY_NAME")"
  echo "cpus=$(nproc)"
  echo "cpu_model=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | xargs)"
  echo "mem_kb=$(grep MemTotal /proc/meminfo | awk '{print $2}')"
  echo "go=$(go version | awk '{print $3}')"
  echo "parca=$(parca --version 2>&1 | head -1)"
  echo "parca_agent=$(parca-agent --version 2>/dev/null | head -1)"
  echo "vegeta=$(vegeta --version 2>&1 | head -1 | tr '\n' ' ')"
  echo "btf=$([ -f /sys/kernel/btf/vmlinux ] && echo yes || echo no)"
  echo "ingest_before_sha256=$(sha256sum /opt/ingest/ingest-before | cut -c1-16)"
  echo "ingest_after_sha256=$(sha256sum /opt/ingest/ingest-after | cut -c1-16)"
} | tee results/environment.txt
rm -rf "$DL"
