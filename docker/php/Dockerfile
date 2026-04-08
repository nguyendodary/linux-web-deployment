FROM php:8.4-fpm-alpine

# ── System dependencies ────────────────────────────────────
RUN apk add --no-cache \
    bash \
    git \
    curl \
    unzip \
    zip \
    libpng-dev \
    libjpeg-turbo-dev \
    libwebp-dev \
    freetype-dev \
    libzip-dev \
    icu-dev \
    oniguruma-dev \
    mysql-client \
    shadow

# ── PHP extensions ─────────────────────────────────────────
RUN docker-php-ext-configure gd \
        --with-freetype \
        --with-jpeg \
        --with-webp \
    && docker-php-ext-install -j$(nproc) \
        pdo_mysql \
        mbstring \
        exif \
        pcntl \
        bcmath \
        gd \
        zip \
        intl \
        opcache

# ── Composer ───────────────────────────────────────────────
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# ── PHP production config ──────────────────────────────────
COPY docker/php/php.ini /usr/local/etc/php/conf.d/custom.ini
COPY docker/php/www.conf /usr/local/etc/php-fpm.d/www.conf

# ── App user (matches www-data uid 82 on alpine) ───────────
RUN usermod -u 1000 www-data && groupmod -g 1000 www-data

WORKDIR /var/www/laravel

USER www-data
