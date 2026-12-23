#!/usr/bin/env bash
set -Eeuo pipefail

readonly OPPO_TAILNET_HOST="${OPPO_TAILNET_HOST:-100.70.139.47}"
readonly OPPO_TAILNET_SSH_PORT="${OPPO_TAILNET_SSH_PORT:-22}"

# Stone always connects to a loopback address inside its own container. socat
# carries that connection through Tailscale's authenticated userspace SOCKS5
# proxy, so neither the Stone web port nor OPPO's SSH port is published.
exec /usr/bin/socat \
    "TCP-LISTEN:2222,bind=127.0.0.1,reuseaddr,fork" \
    "SOCKS5:127.0.0.1:${OPPO_TAILNET_HOST}:${OPPO_TAILNET_SSH_PORT},socksport=1055"
