#!/usr/bin/env bash
set -Eeuo pipefail

readonly TAILSCALE_DIR="/data/stone/tailscale"
readonly AUTH_FILE="${TAILSCALE_DIR}/first-boot-auth-key"
readonly CONFIG_FILE="${TAILSCALE_DIR}/bootstrap.json"
readonly CONFIGURED_MARKER="${TAILSCALE_DIR}/configured"

mkdir -p "${TAILSCALE_DIR}"
chmod 0700 "${TAILSCALE_DIR}"

if [[ -e "${CONFIGURED_MARKER}" || -z "${TAILSCALE_AUTHKEY:-}" ]]; then
    exit 0
fi

umask 077
auth_key="${TAILSCALE_AUTHKEY//$'\n'/}"
unset TAILSCALE_AUTHKEY
printf '%s' "${auth_key}" > "${AUTH_FILE}"
unset auth_key

# tailscaled reads this declarative configuration before opening its LocalAPI.
# Besides avoiding a long-lived key in the environment, this lets the daemon
# authenticate in sandboxes where a separate CLI process cannot obtain the
# caller identity needed for LocalAPI preference writes.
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
    }' > "${CONFIG_FILE}"
chmod 0600 "${AUTH_FILE}" "${CONFIG_FILE}"
