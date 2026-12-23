#!/usr/bin/env bash
set -Eeuo pipefail

readonly DATA_DIR="/data/stone"

export BESZEL_HUB_USER_EMAIL="stone-monitor@stone.local"
export BESZEL_HUB_USER_PASSWORD="$(<"${DATA_DIR}/beszel-admin-password")"
export BESZEL_HUB_CHECK_UPDATES="false"

exec /opt/beszel/beszel serve \
    --http="127.0.0.1:8090" \
    --dir="${DATA_DIR}/beszel"
