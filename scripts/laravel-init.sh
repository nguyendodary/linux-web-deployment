#!/usr/bin/env bash
# =============================================================
# laravel-init.sh — Bootstrap Laravel inside the php container
# Run once after `docker compose up -d`
# =============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -f "${SCRIPT_DIR}/.env.deploy.local" ]]; then
    source "${SCRIPT_DIR}/.env.deploy.local"
else
    source "${SCRIPT_DIR}/.env.deploy"
fi

APP_DIR="/var/www/laravel"
PHP="docker compose exec php"

echo ""
echo "▶ Installing Composer dependencies..."
$PHP composer install --no-dev --optimize-autoloader --no-interaction

echo ""
echo "▶ Configuring .env inside container..."
$PHP bash -c "
    cp .env.example .env 2>/dev/null || true

    set_env() {
        local key=\$1 val=\$2
        if grep -q \"^\${key}=\" .env; then
            sed -i \"s|^\${key}=.*|\${key}=\${val}|\" .env
        else
            echo \"\${key}=\${val}\" >> .env
        fi
    }

    set_env APP_NAME        '\"${APP_NAME}\"'
    set_env APP_ENV         '${APP_ENV}'
    set_env APP_DEBUG       '${APP_DEBUG}'
    set_env APP_URL         '${APP_URL}'
    set_env DB_CONNECTION   'mysql'
    set_env DB_HOST         'mysql'
    set_env DB_PORT         '3306'
    set_env DB_DATABASE     '${DB_DATABASE}'
    set_env DB_USERNAME     '${DB_USERNAME}'
    set_env DB_PASSWORD     '${DB_PASSWORD}'
    set_env CACHE_DRIVER    'file'
    set_env SESSION_DRIVER  'file'
    set_env QUEUE_CONNECTION 'sync'
    set_env LOG_CHANNEL     'stack'
    set_env LOG_LEVEL       'error'
"

echo ""
echo "▶ Generating application key..."
$PHP php artisan key:generate --force

echo ""
echo "▶ Running migrations..."
$PHP php artisan migrate --force --no-interaction

echo ""
echo "▶ Optimizing Laravel..."
$PHP php artisan config:cache
$PHP php artisan route:cache
$PHP php artisan view:cache
$PHP php artisan event:cache
$PHP php artisan optimize

echo ""
echo "▶ Creating storage symlink..."
$PHP php artisan storage:link 2>/dev/null || true

echo ""
echo "▶ Fixing permissions..."
$PHP bash -c "
    chown -R www-data:www-data storage bootstrap/cache
    chmod -R 775 storage bootstrap/cache
" 2>/dev/null || true

echo ""
echo "✔ Laravel is ready at ${APP_URL}"
