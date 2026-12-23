#!/usr/bin/env bash
set -u

readonly SETUP_FILE="/data/stone/setup-token"
readonly STATUS_URL="http://127.0.0.1:8080/v1/setup/status"

while true; do
    status_json="$(curl -fsS -m 3 "${STATUS_URL}" 2>/dev/null || true)"
    if [[ -n "${status_json}" ]] &&
        printf '%s' "${status_json}" | jq -e '.admin_configured == true' >/dev/null 2>&1; then
        rm -f "${SETUP_FILE}"
        exit 0
    fi
    sleep 5
done
