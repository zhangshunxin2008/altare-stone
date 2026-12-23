#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_SOCKET="/data/stone/tailscale/tailscaled.sock"
readonly TAILSCALE_DIR="/data/stone/tailscale"
readonly TAILSCALE_HOSTNAME="stone-altare-prod"
readonly AUTH_FILE="${TAILSCALE_DIR}/first-boot-auth-key"
readonly UP_LOG="${TAILSCALE_DIR}/first-boot-up.log"

cleanup() {
    rm -f "${AUTH_FILE}" "${UP_LOG}"
}
trap cleanup EXIT

for _ in $(seq 1 60); do
    if /opt/stone/tailscale --socket="${TAILSCALE_SOCKET}" version >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

echo "[tailscale-auth] runtime uid=$(id -u); socket uid=$(stat -c %u "${TAILSCALE_SOCKET}")"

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

# Passing a mode-0600 file through the documented file: form keeps the
# one-time secret out of the process argument list and environment.
umask 077
printf '%s' "${auth_key}" > "${AUTH_FILE}"
unset auth_key

if ! /opt/stone/tailscale \
    --socket="${TAILSCALE_SOCKET}" up \
    --auth-key="file:${AUTH_FILE}" \
    --hostname="${TAILSCALE_HOSTNAME}" \
    --timeout=90s >"${UP_LOG}" 2>&1; then
    detail="$(
        sed -E \
            -e 's/tskey-[A-Za-z0-9_-]+/<redacted>/g' \
            -e 's#https://login\.tailscale\.com/[^ ]+#<login-url>#g' \
            "${UP_LOG}" |
            tr '\n' ' ' |
            cut -c1-600
    )"
    echo "[tailscale-auth] Authorization failed: ${detail}" >&2
    exit 1
fi

echo "[tailscale-auth] The private tailnet connection is online."
