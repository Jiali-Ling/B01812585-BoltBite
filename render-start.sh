#!/bin/sh
# Start-up script for Render: SQLite database, demo data, then Apache.
set -e
cd /var/www/html

PORT="${PORT:-10000}"
sed -ri "s/Listen 80$/Listen ${PORT}/" /etc/apache2/ports.conf
sed -ri "s/<VirtualHost \*:80>/<VirtualHost *:${PORT}>/" /etc/apache2/sites-available/000-default.conf

# Write a .env from Render's environment variables
if [ -z "$APP_KEY" ]; then
  APP_KEY="base64:$(head -c 32 /dev/urandom | base64)"
fi
cat > .env <<ENV
APP_NAME=BoltBite
APP_ENV=production
APP_KEY=${APP_KEY}
APP_DEBUG=false
APP_URL=${APP_URL:-${RENDER_EXTERNAL_URL:-http://localhost}}
LOG_CHANNEL=stderr
DB_CONNECTION=sqlite
DB_DATABASE=/var/www/html/database/database.sqlite
SESSION_DRIVER=file
CACHE_DRIVER=file
QUEUE_CONNECTION=sync
FILESYSTEM_DISK=public
ENV

# Fresh demo database with demo accounts and sample restaurants
touch database/database.sqlite
php artisan migrate --force --seed
php artisan storage:link || true
php artisan config:cache
php artisan view:cache

chown -R www-data:www-data storage bootstrap/cache database

exec apache2-foreground
