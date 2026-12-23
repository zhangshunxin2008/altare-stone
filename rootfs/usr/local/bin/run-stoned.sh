#!/usr/bin/env bash
set -Eeuo pipefail

readonly DATA_DIR="/data/stone"

export STONED_ADDR="127.0.0.1:8787"
export STONED_LOOPBACK_ADDR="127.0.0.1:8788"
export STONED_DB="${DATA_DIR}/stoned.db"
export STONED_VAULT_PASSPHRASE="$(<"${DATA_DIR}/vault-passphrase")"
export STONED_TLS="0"

if [[ -s "${DATA_DIR}/setup-token" ]]; then
    export STONED_SETUP_TOKEN="$(<"${DATA_DIR}/setup-token")"
else
    unset STONED_SETUP_TOKEN
fi

exec /opt/stone/stoned
