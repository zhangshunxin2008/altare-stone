#!/usr/bin/env bash
set -Eeuo pipefail

readonly DATA_DIR="/data/stone"

export BESZEL_AGENT_HUB_URL="http://127.0.0.1:8090"
export BESZEL_AGENT_TOKEN_FILE="${DATA_DIR}/beszel-agent-token"
export BESZEL_AGENT_KEY_FILE="${DATA_DIR}/beszel-hub-public-key"
export BESZEL_AGENT_DATA_DIR="${DATA_DIR}/beszel-agent"
export BESZEL_AGENT_DISABLE_SSH="true"
export BESZEL_AGENT_SKIP_SYSTEMD="true"
export BESZEL_AGENT_SKIP_GPU="true"
export BESZEL_AGENT_USE_CGROUP="true"
export BESZEL_AGENT_FILESYSTEM="/data"
export BESZEL_AGENT_DISK_QUOTA_BYTES="${BESZEL_AGENT_DISK_QUOTA_BYTES:-16106127360}"
export BESZEL_AGENT_DISK_USAGE_PATH="${BESZEL_AGENT_DISK_USAGE_PATH:-/data}"
export BESZEL_AGENT_SYSTEM_NAME="Docker · docker.592059.xyz"

exec /opt/beszel/beszel-agent
