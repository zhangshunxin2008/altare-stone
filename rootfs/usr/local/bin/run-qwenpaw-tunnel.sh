#!/usr/bin/env bash
set -Eeuo pipefail

# QwenPaw is managed over the same private Tailscale userspace connection as
# OPPO. Keep a separate loopback port so the two node registrations do not
# share or replace each other's SSH entry.
export TAILNET_PROXY_LISTEN_PORT=2223
export TAILNET_PROXY_TARGET_HOST="${QWENPAW_TAILNET_HOST:-100.119.209.61}"
export TAILNET_PROXY_TARGET_PORT="${QWENPAW_TAILNET_SSH_PORT:-22}"

exec /usr/bin/python3 /opt/stone/oppo_proxy.py
