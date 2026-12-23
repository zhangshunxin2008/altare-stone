#!/usr/bin/env bash
set -Eeuo pipefail

# Stone always connects to a loopback address inside its own container. The
# forwarder carries that connection through Tailscale's authenticated
# userspace SOCKS5 proxy, so neither the Stone web port nor OPPO's SSH port is
# published.
exec /usr/bin/python3 /opt/stone/oppo_proxy.py
