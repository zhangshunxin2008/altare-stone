#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_DIR="/data/stone/tailscale"
readonly STATE_FILE="${TAILSCALE_DIR}/tailscaled.state"
readonly SOCKET_FILE="${TAILSCALE_DIR}/tailscaled.sock"
readonly BOOTSTRAP_CONFIG="${TAILSCALE_DIR}/bootstrap.json"

install -d -m 0700 "${TAILSCALE_DIR}"

daemon_args=(
    --tun=userspace-networking
    --state="${STATE_FILE}"
    --socket="${SOCKET_FILE}"
    --socks5-server=127.0.0.1:1055
)
if [[ -s "${BOOTSTRAP_CONFIG}" ]]; then
    daemon_args+=(--config="${BOOTSTRAP_CONFIG}")
fi

# Userspace networking keeps this container independent of /dev/net/tun.
# The SOCKS listener is loopback-only; no tailnet routes or exit node are
# advertised, and the Stone web server remains outside the tailnet.
exec /opt/stone/tailscaled "${daemon_args[@]}"
