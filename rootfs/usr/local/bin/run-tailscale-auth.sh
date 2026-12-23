#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_SOCKET="/data/stone/tailscale/tailscaled.sock"
readonly TAILSCALE_HOSTNAME="stone-altare-prod"

for _ in $(seq 1 60); do
    if /opt/stone/tailscale --socket="${TAILSCALE_SOCKET}" version >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

backend_state="$(
    /opt/stone/tailscale --socket="${TAILSCALE_SOCKET}" status --json 2>/dev/null |
        jq -r '.BackendState // empty' ||
        true
)"
if [[ "${backend_state}" == "Running" ]]; then
    echo "[tailscale-auth] The node is already authenticated."
    exit 0
fi

if [[ -z "${TAILSCALE_AUTHKEY:-}" ]]; then
    echo "[tailscale-auth] No first-boot auth key was supplied."
    exit 0
fi

auth_key="${TAILSCALE_AUTHKEY//$'\n'/}"
unset TAILSCALE_AUTHKEY

# TS_AUTHKEY keeps the one-time secret out of the process argument list.
# Output is suppressed so a failed attempt cannot echo the credential.
if ! TS_AUTHKEY="${auth_key}" /opt/stone/tailscale \
    --socket="${TAILSCALE_SOCKET}" up \
    --hostname="${TAILSCALE_HOSTNAME}" \
    --timeout=90s >/dev/null 2>&1; then
    echo "[tailscale-auth] Authorization failed; the key was not logged." >&2
    exit 1
fi

unset auth_key
echo "[tailscale-auth] The private tailnet connection is online."
