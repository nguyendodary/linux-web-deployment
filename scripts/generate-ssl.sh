#!/usr/bin/env bash
# =============================================================
# generate-ssl.sh — Generate self-signed SSL cert + DH params
# Runs inside a temporary Alpine container (no OpenSSL needed
# on the Windows host)
# =============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SSL_DIR="${SCRIPT_DIR}/ssl"

# Load env
if [[ -f "${SCRIPT_DIR}/.env.deploy.local" ]]; then
    source "${SCRIPT_DIR}/.env.deploy.local"
else
    source "${SCRIPT_DIR}/.env.deploy"
fi

mkdir -p "${SSL_DIR}"

echo "[SSL] Generating self-signed certificate for: ${DOMAIN}"

docker run --rm \
    -v "${SSL_DIR}:/ssl" \
    alpine/openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /ssl/privkey.pem \
        -out    /ssl/fullchain.pem \
        -subj   "/C=US/ST=State/L=City/O=${APP_NAME}/CN=${DOMAIN}"

echo "[SSL] Generating DH params (this takes ~30s)..."

docker run --rm \
    -v "${SSL_DIR}:/ssl" \
    alpine/openssl dhparam -out /ssl/dhparam.pem 2048

echo "[SSL] Done. Certs written to ./ssl/"
ls -lh "${SSL_DIR}"
