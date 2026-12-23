#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_DIR="/data/stone/tailscale"
readonly STATE_FILE="${TAILSCALE_DIR}/tailscaled.state"
readonly SOCKET_FILE="${TAILSCALE_DIR}/tailscaled.sock"
readonly BOOTSTRAP_CONFIG="${TAILSCALE_DIR}/bootstrap.json"
readonly AUTH_FILE="${TAILSCALE_DIR}/first-boot-auth-key"
readonly CONFIGURED_MARKER="${TAILSCALE_DIR}/configured"

install -d -m 0700 "${TAILSCALE_DIR}"

if [[ ! -e "${CONFIGURED_MARKER}" && -n "${TAILSCALE_AUTHKEY:-}" ]]; then
    umask 077
    auth_key="${TAILSCALE_AUTHKEY//$'\n'/}"
    unset TAILSCALE_AUTHKEY
    printf '%s' "${auth_key}" > "${AUTH_FILE}"
    unset auth_key

    # tailscaled reads this before opening its LocalAPI. Besides removing the
    # key from the long-lived environment, this authenticates in sandboxes
    # where a separate CLI process cannot obtain a writable LocalAPI identity.
    jq -n \
        --arg auth_key "file:${AUTH_FILE}" \
        --arg hostname "stone-altare-prod" \
        --arg operator "root" \
        '{
            version: "alpha0",
            authKey: $auth_key,
            enabled: true,
            operatorUser: $operator,
            hostname: $hostname,
            acceptRoutes: false
        }' > "${BOOTSTRAP_CONFIG}"
    chmod 0600 "${AUTH_FILE}" "${BOOTSTRAP_CONFIG}"
fi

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
