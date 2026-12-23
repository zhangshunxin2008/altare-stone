#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_DIR="/data/stone/tailscale"
readonly STATE_FILE="${TAILSCALE_DIR}/tailscaled.state"
readonly SOCKET_FILE="${TAILSCALE_DIR}/tailscaled.sock"
readonly BOOTSTRAP_CONFIG="${TAILSCALE_DIR}/bootstrap.json"
readonly AUTH_FILE="${TAILSCALE_DIR}/first-boot-auth-key"
readonly CONFIGURED_MARKER="${TAILSCALE_DIR}/configured"
readonly PENDING_FINGERPRINT="${TAILSCALE_DIR}/pending-key.sha256"

install -d -m 0700 "${TAILSCALE_DIR}"

if [[ -n "${TAILSCALE_AUTHKEY:-}" ]]; then
    umask 077
    auth_key="${TAILSCALE_AUTHKEY//$'\n'/}"
    unset TAILSCALE_AUTHKEY

    # Rotate the node only when the configured key changes. Storing only a
    # SHA-256 fingerprint lets later starts distinguish the key that is still
    # present in the environment from a newly supplied bootstrap key.
    auth_fingerprint="$(
        printf '%s' "${auth_key}" | sha256sum | awk '{print $1}'
    )"
    configured_fingerprint=""
    if [[ -r "${CONFIGURED_MARKER}" ]]; then
        configured_fingerprint="$(<"${CONFIGURED_MARKER}")"
    fi

    if [[ "${auth_fingerprint}" != "${configured_fingerprint}" ]]; then
        # A new key belongs to a new tailnet identity. Remove only Stone's
        # private tailscaled state; OPPO and the rest of the tailnet are not
        # modified by this reset.
        rm -f \
            "${STATE_FILE}" \
            "${BOOTSTRAP_CONFIG}" \
            "${AUTH_FILE}" \
            "${CONFIGURED_MARKER}" \
            "${PENDING_FINGERPRINT}"
        printf '%s\n' "${auth_fingerprint}" > "${PENDING_FINGERPRINT}"
        chmod 0600 "${PENDING_FINGERPRINT}"

        printf '%s' "${auth_key}" > "${AUTH_FILE}"
        chmod 0600 "${AUTH_FILE}"

        # tailscaled reads this before opening its LocalAPI. Besides removing
        # the key from the long-lived environment, this authenticates in
        # sandboxes where a separate CLI process cannot obtain a writable
        # LocalAPI identity.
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
        chmod 0600 "${BOOTSTRAP_CONFIG}"
    fi
    unset auth_key
    unset auth_fingerprint configured_fingerprint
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
