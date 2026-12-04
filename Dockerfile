# ---------- 1. Build front-end assets (Vite / Tailwind) ----------
FROM node:20-alpine AS assets
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

# ---------- 2. Install PHP dependencies ----------
FROM composer:2 AS vendor
WORKDIR /app
COPY . .
RUN composer install --no-dev --no-interaction --prefer-dist --optimize-autoloader --no-scripts --ignore-platform-reqs

# ---------- 3. Runtime: PHP 8.2 + Apache ----------
FROM php:8.2-apache

RUN apt-get update \
 && apt-get install -y --no-install-recommends libpng-dev libjpeg62-turbo-dev libwebp-dev libfreetype6-dev libzip-dev libsqlite3-dev unzip \
 && docker-php-ext-configure gd --with-jpeg --with-webp --with-freetype \
 && docker-php-ext-install gd pdo_sqlite zip \
 && a2enmod rewrite \
 && rm -rf /var/lib/apt/lists/*

# Serve Laravel from /public
ENV APACHE_DOCUMENT_ROOT=/var/www/html/public
RUN sed -ri 's!/var/www/html!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/sites-available/*.conf \
 && sed -ri 's!/var/www/!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/apache2.conf /etc/apache2/conf-available/*.conf \
 && printf '<Directory /var/www/html/public>\n    AllowOverride All\n</Directory>\n' > /etc/apache2/conf-available/laravel.conf \
 && a2enconf laravel

WORKDIR /var/www/html
COPY . .

# SQLite fix: the original migration allowed only admin/user/guest, and the later
# change that adds "merchant" runs on MySQL only. Allow "merchant" from the start.
RUN sed -i "s/\['admin', 'user', 'guest'\]/['admin', 'merchant', 'user', 'guest']/" \
    database/migrations/2025_11_18_150317_add_role_to_users_table.php

# Render serves the site over HTTPS through a proxy. Trust it, so CSS/JS links
# are generated as https:// (otherwise the browser blocks them and the page has no styling).
RUN sed -i 's/    protected \$proxies;/    protected $proxies = "*";/' app/Http/Middleware/TrustProxies.php
COPY --from=vendor /app/vendor ./vendor
COPY --from=assets /app/public/build ./public/build

RUN php artisan package:discover --ansi \
 && chown -R www-data:www-data storage bootstrap/cache \
 && chmod +x render-start.sh

EXPOSE 10000
CMD ["./render-start.sh"]
