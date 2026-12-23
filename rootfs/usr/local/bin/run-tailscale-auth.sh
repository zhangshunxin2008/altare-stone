#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_DIR="/data/stone/tailscale"
readonly TAILSCALE_SOCKET="${TAILSCALE_DIR}/tailscaled.sock"
readonly AUTH_FILE="${TAILSCALE_DIR}/first-boot-auth-key"
readonly CONFIG_FILE="${TAILSCALE_DIR}/bootstrap.json"
readonly CONFIGURED_MARKER="${TAILSCALE_DIR}/configured"

for _ in $(seq 1 120); do
    backend_state="$(
        /opt/stone/tailscale --socket="${TAILSCALE_SOCKET}" status --json 2>/dev/null |
            jq -r '.BackendState // empty' ||
            true
    )"
    if [[ "${backend_state}" == "Running" ]]; then
        # The daemon has persisted the node identity in tailscaled.state.
        # Remove the one-time bootstrap secret and keep only a non-secret
        # marker so later starts reconnect from the persistent state.
        rm -f "${AUTH_FILE}" "${CONFIG_FILE}"
        : > "${CONFIGURED_MARKER}"
        chmod 0600 "${CONFIGURED_MARKER}"
        echo "[tailscale-auth] The private tailnet connection is online."
        exit 0
    fi
    sleep 1
done

if [[ -s "${CONFIG_FILE}" ]]; then
    echo "[tailscale-auth] Timed out waiting for the configured node to come online." >&2
    exit 1
fi

echo "[tailscale-auth] No first-boot auth key is waiting to be applied."
