# FastShop 本地开发 PHP-FPM 镜像（Phase 1 新增资产）
# 依据：.planning/phases/01-mac-docker/01-RESEARCH.md Pattern 2
# 严禁在镜像内安装 PHP 依赖或 COPY php/ 源码 —— vendor 已随仓库提交，靠 bind mount 进容器
FROM php:8.3-fpm

RUN apt-get update && apt-get install -y --no-install-recommends \
        libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
        libzip-dev libonig-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) bcmath gd mysqli pdo_mysql zip \
    # D-02 锁版：升级时改此处版本号并重建镜像（版本依据 = 02-RESEARCH.md Standard Stack 本机运行镜像实测 6.3.0）
    && pecl install redis-6.3.0 \
    && docker-php-ext-enable redis \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /var/www/html
