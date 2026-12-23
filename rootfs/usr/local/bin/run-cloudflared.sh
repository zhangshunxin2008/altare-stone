#!/usr/bin/env bash
set -Eeuo pipefail

if [[ -z "${TUNNEL_TOKEN:-}" ]]; then
    echo "[cloudflared] TUNNEL_TOKEN is not configured in the Altare environment." >&2
    exit 1
fi

exec /usr/local/bin/cloudflared tunnel --no-autoupdate run
