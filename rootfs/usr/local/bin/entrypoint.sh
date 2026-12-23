#!/usr/bin/env bash
set -Eeuo pipefail

readonly DATA_DIR="/data/stone"
readonly BESZEL_DIR="${DATA_DIR}/beszel"
readonly BESZEL_AGENT_DIR="${DATA_DIR}/beszel-agent"
readonly VAULT_FILE="${DATA_DIR}/vault-passphrase"
readonly SETUP_FILE="${DATA_DIR}/setup-token"
readonly BESZEL_PASSWORD_FILE="${DATA_DIR}/beszel-admin-password"
readonly BESZEL_AGENT_TOKEN_FILE="${DATA_DIR}/beszel-agent-token"
readonly BESZEL_HUB_KEY_FILE="${DATA_DIR}/beszel-hub-public-key"
readonly BESZEL_IDENTITY="stone-monitor@stone.local"

umask 077
mkdir -p "${DATA_DIR}" "${BESZEL_DIR}" "${BESZEL_AGENT_DIR}"
chmod 0700 "${DATA_DIR}" "${BESZEL_DIR}" "${BESZEL_AGENT_DIR}"

random_hex() {
    od -An -N32 -tx1 /dev/urandom | tr -d ' \n'
}

write_secret() {
    local target="$1"
    local value="$2"
    printf '%s' "${value}" > "${target}"
    chmod 0600 "${target}"
}

if [[ ! -s "${VAULT_FILE}" ]]; then
    write_secret "${VAULT_FILE}" "$(random_hex)"
fi

if [[ ! -s "${BESZEL_PASSWORD_FILE}" ]]; then
    write_secret "${BESZEL_PASSWORD_FILE}" "$(random_hex)"
fi

# The environment token is only an optional first-boot input. Once the Stone
# database exists, the persistent file is the sole source of truth.
if [[ ! -e "${DATA_DIR}/stoned.db" && ! -s "${SETUP_FILE}" ]]; then
    if [[ -n "${STONE_SETUP_TOKEN:-}" ]]; then
        write_secret "${SETUP_FILE}" "${STONE_SETUP_TOKEN}"
    else
        write_secret "${SETUP_FILE}" "$(random_hex)"
    fi
fi
unset STONE_SETUP_TOKEN

hub_pid=""
stop_temporary_hub() {
    if [[ -n "${hub_pid}" ]] && kill -0 "${hub_pid}" 2>/dev/null; then
        kill -TERM "${hub_pid}" 2>/dev/null || true
        wait "${hub_pid}" 2>/dev/null || true
    fi
}
trap stop_temporary_hub EXIT INT TERM

provision_beszel() {
    local base_url="http://127.0.0.1:8090"
    local healthy=false
    local auth_body
    local session_token
    local agent_token
    local hub_key

    /usr/local/bin/run-beszel-hub.sh >/tmp/beszel-provision.log 2>&1 &
    hub_pid="$!"

    for _ in $(seq 1 60); do
        if curl -fsS -m 2 "${base_url}/api/health" >/dev/null 2>&1; then
            healthy=true
            break
        fi
        if ! kill -0 "${hub_pid}" 2>/dev/null; then
            echo "[stone-init] Beszel Hub exited during its first start." >&2
            return 1
        fi
        sleep 1
    done

    if [[ "${healthy}" != "true" ]]; then
        echo "[stone-init] Beszel Hub did not become ready." >&2
        return 1
    fi

    auth_body="$(
        jq -nc --rawfile password "${BESZEL_PASSWORD_FILE}" \
            --arg identity "${BESZEL_IDENTITY}" \
            '{identity: $identity, password: ($password | rtrimstr("\n"))}'
    )"
    session_token="$(
        printf '%s' "${auth_body}" |
            curl -fsS -H 'Content-Type: application/json' \
                --data-binary @- \
                "${base_url}/api/collections/users/auth-with-password" |
            jq -er '.token'
    )"
    unset auth_body

    agent_token="$(
        curl -fsS -H "Authorization: ${session_token}" \
            "${base_url}/api/beszel/universal-token" |
            jq -r 'select(.active == true and .permanent == true) | .token // empty'
    )"

    if [[ -z "${agent_token}" ]]; then
        agent_token="$(
            curl -fsS -H "Authorization: ${session_token}" \
                -H 'Content-Type: application/json' \
                --data-binary '{"enable":1,"permanent":1}' \
                "${base_url}/api/beszel/universal-token" |
                jq -er 'select(.active == true and .permanent == true) | .token'
        )"
    fi

    hub_key="$(
        curl -fsS -H "Authorization: ${session_token}" \
            "${base_url}/api/beszel/getkey" |
            jq -er '.key'
    )"

    write_secret "${BESZEL_AGENT_TOKEN_FILE}" "${agent_token}"
    write_secret "${BESZEL_HUB_KEY_FILE}" "${hub_key}"
    unset session_token agent_token hub_key

    stop_temporary_hub
    hub_pid=""
    echo "[stone-init] Local monitoring was provisioned."
}

provision_beszel
trap - EXIT INT TERM

exec /usr/bin/supervisord -c /etc/supervisor/supervisord.conf
