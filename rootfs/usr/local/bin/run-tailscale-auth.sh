#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_DIR="/data/stone/tailscale"
readonly TAILSCALE_SOCKET="${TAILSCALE_DIR}/tailscaled.sock"
readonly AUTH_FILE="${TAILSCALE_DIR}/first-boot-auth-key"
readonly CONFIG_FILE="${TAILSCALE_DIR}/bootstrap.json"
readonly CONFIGURED_MARKER="${TAILSCALE_DIR}/configured"
readonly PENDING_FINGERPRINT="${TAILSCALE_DIR}/pending-key.sha256"

for _ in $(seq 1 120); do
    backend_state="$(
        /opt/stone/tailscale --socket="${TAILSCALE_SOCKET}" status --json 2>/dev/null |
            jq -r '.BackendState // empty' ||
            true
    )"
    if [[ "${backend_state}" == "Running" ]]; then
        # The daemon has persisted the node identity in tailscaled.state.
        # Remove the one-time bootstrap secret and keep only a non-secret
        # fingerprint so later starts reconnect from the persistent state and
        # can recognize a newly supplied bootstrap key.
        rm -f "${AUTH_FILE}" "${CONFIG_FILE}"
        if [[ -r "${PENDING_FINGERPRINT}" ]]; then
            mv -f "${PENDING_FINGERPRINT}" "${CONFIGURED_MARKER}"
        else
            : > "${CONFIGURED_MARKER}"
        fi
        chmod 0600 "${CONFIGURED_MARKER}"

        # Make the existing Beszel hub reachable to this private tailnet only.
        # This is a plain TCP Serve mapping; it does not enable Funnel and does
        # not expose the monitoring UI on the public Stone domain.
        /opt/stone/tailscale --socket="${TAILSCALE_SOCKET}" \
            serve --bg --tcp=8090 tcp://127.0.0.1:8090 >/dev/null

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
